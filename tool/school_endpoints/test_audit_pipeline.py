"""Synthetic, offline safety and rebuild tests; never fetch an institution."""
import copy
import json
import socket
import ssl
import tempfile
import threading
import time
import unittest
from pathlib import Path
from unittest.mock import patch

import audit_pipeline as audit

URL = 'https://official.example.edu.cn/notice.htm'
BODY = '<html><title>示例大学教务处</title><meta name="publishdate" content="2026-10-01"><a href="http://academic.example.edu.cn/login">教务系统</a><p>示例大学教务处 校园网 VPN</p></html>'.encode()


class NetworkTests(unittest.TestCase):
    def fetch(self, **kwargs):
        return audit.safe_fetch(URL, {'official.example.edu.cn'}, school_identity_literal='示例大学', **kwargs)

    def test_valid_public_evidence_not_auto_verified(self):
        with patch.object(audit, 'public_addresses', return_value=['8.8.8.8']), patch.object(audit, '_throttle'), patch.object(audit, '_request', return_value=(200, BODY, 'text/html')):
            value = self.fetch()
        self.assertEqual(value['status'], 'insufficient_evidence')
        self.assertTrue(value['identityMatched'])
        self.assertEqual(value['publishedAt'], '2026-10-01')
        self.assertNotIn('body', value)
        self.assertFalse(value['targetsFetched'])

    def test_unreviewed_host_never_resolves(self):
        with patch.object(audit, 'public_addresses') as dns:
            value = audit.safe_fetch(URL, set())
        dns.assert_not_called()
        self.assertEqual(value['network'], 'rejected')

    def test_loopback_and_private_dns(self):
        for ip in ('127.0.0.1', '10.1.2.3', '169.254.169.254', '::1', 'fc00::1', '192.0.2.1'):
            with self.subTest(ip=ip), patch.object(audit.socket, 'getaddrinfo', return_value=[(None, None, None, None, (ip, 443))]):
                with self.assertRaises(ValueError):
                    audit.public_addresses('official.example.edu.cn')

    def test_mixed_dns_rejected(self):
        with patch.object(audit.socket, 'getaddrinfo', return_value=[(0, 0, 0, 0, ('8.8.8.8', 443)), (0, 0, 0, 0, ('10.0.0.1', 443))]):
            with self.assertRaises(ValueError):
                audit.public_addresses('official.example.edu.cn')

    def test_dns_addresses_deduplicated(self):
        with patch.object(audit.socket, 'getaddrinfo', return_value=[(0, 0, 0, 0, ('8.8.8.8', 443))] * 2):
            self.assertEqual(audit.public_addresses('official.example.edu.cn'), ['8.8.8.8'])

    def test_redirect_not_followed(self):
        with patch.object(audit, 'public_addresses', return_value=['8.8.8.8']), patch.object(audit, '_throttle'), patch.object(audit, '_request', return_value=(302, b'', 'text/html')) as request:
            value = self.fetch()
        self.assertEqual(request.call_count, 1)
        self.assertEqual(value['network'], 'redirect_not_followed')
        self.assertFalse(value['redirectsFollowed'])

    def test_timeout_retry_bounded(self):
        with patch.object(audit, 'public_addresses', return_value=['8.8.8.8']), patch.object(audit, '_throttle'), patch.object(audit, '_request', side_effect=TimeoutError) as request:
            value = self.fetch(retries=1)
        self.assertEqual(request.call_count, 2)
        self.assertEqual(value['network'], 'timeout')

    def test_no_retry_default(self):
        with patch.object(audit, 'public_addresses', return_value=['8.8.8.8']), patch.object(audit, '_throttle'), patch.object(audit, '_request', side_effect=TimeoutError) as request:
            self.fetch()
        self.assertEqual(request.call_count, 1)

    def test_unsafe_bounds(self):
        for options in ({'retries': 2}, {'timeout': (6, 10)}, {'timeout': (5, 11)}, {'max_body_bytes': audit.MAX_BODY + 1}):
            with self.subTest(options=options), self.assertRaises(ValueError):
                self.fetch(**options)

    def test_tls_failure_classified(self):
        with patch.object(audit, 'public_addresses', return_value=['8.8.8.8']), patch.object(audit, '_throttle'), patch.object(audit, '_request', side_effect=ssl.SSLError):
            self.assertEqual(self.fetch()['network'], 'tls_error')

    def test_dns_failure_classified(self):
        with patch.object(audit, 'public_addresses', side_effect=socket.gaierror):
            self.assertEqual(self.fetch()['network'], 'dns_error')

    def test_http_failure_classified(self):
        with patch.object(audit, 'public_addresses', return_value=['8.8.8.8']), patch.object(audit, '_throttle'), patch.object(audit, '_request', return_value=(403, b'', 'text/html')):
            self.assertEqual(self.fetch()['reason'], 'http_403')

    def test_body_size_rejected(self):
        with patch.object(audit, 'public_addresses', return_value=['8.8.8.8']), patch.object(audit, '_throttle'), patch.object(audit, '_request', side_effect=ValueError('body_too_large')):
            self.assertEqual(self.fetch()['reason'], 'body_too_large')

    def test_sensitive_and_malicious_urls(self):
        for url in ('http://official.example.edu.cn/', 'file:///x', 'javascript:alert(1)', 'https://u:p@official.example.edu.cn/', 'https://127.0.0.1/', 'https://official.example.edu.cn:0/', 'https://official.example.edu.cn:99999/', 'https://official.example.edu.cn/?token=secret', 'https://official.example.edu.cn/%0a', 'https://official.example.edu.cn/\\x', 'https://official.example.edu.cn/#x'):
            with self.subTest(url=url), self.assertRaises(ValueError):
                audit.strict_url(url, source=True)

    def test_http_target_retained(self):
        self.assertEqual(audit.strict_url('http://academic.example.edu.cn/login').scheme, 'http')

    def test_identity_mismatch_not_trusted(self):
        value = audit.extract_public_metadata(BODY, URL, '另一大学')
        self.assertFalse(value['identityMatched'])
        self.assertEqual(value['sourceTitle'], '')

    def test_personal_labels_not_persisted(self):
        body = (BODY.decode() + '<a href="https://example.edu.cn/">教务获奖名单张三123456</a>').encode()
        value = audit.extract_public_metadata(body, URL, '示例大学')
        self.assertEqual(len(value['links']), 1)

    def test_pinned_connection_uses_ip_and_sni(self):
        raw = unittest.mock.Mock()
        wrapped = unittest.mock.Mock()
        with patch.object(audit.ssl, 'create_default_context') as context, patch.object(audit.socket, 'create_connection', return_value=raw) as connect:
            context.return_value.wrap_socket.return_value = wrapped
            connection = audit._PinnedHTTPS('official.example.edu.cn', '8.8.8.8', 5, 10)
            connection.connect()
        connect.assert_called_once_with(('8.8.8.8', 443), 5)
        context.return_value.wrap_socket.assert_called_once_with(raw, server_hostname='official.example.edu.cn')
        wrapped.settimeout.assert_called_once_with(10)

    def test_doh_bootstrap_and_cname(self):
        answers = [
            {'Status': 0, 'Question': [{'name': 'official.example.edu.cn', 'type': 1}],
             'Answer': [{'name': 'official.example.edu.cn', 'type': 5, 'data': 'service.example.edu.cn.'}, {'name': 'service.example.edu.cn', 'type': 1, 'data': '8.8.8.8'}]},
            {'Status': 0, 'Question': [{'name': 'official.example.edu.cn.', 'type': 28}]},
        ]
        with patch.object(audit, '_throttle'), patch.object(audit, '_request', side_effect=[(200, json.dumps(row).encode(), 'application/dns-json') for row in answers]) as request:
            self.assertEqual(audit.doh_public_addresses('official.example.edu.cn'), ['8.8.8.8'])
        self.assertEqual(request.call_count, 2)
        self.assertEqual(request.call_args.args[1], '1.1.1.1')
        self.assertEqual(request.call_args.args[2], (3, 5))
        self.assertEqual(request.call_args.args[3], 65536)

    def test_doh_wrong_question_rejected(self):
        result = {'Status': 0, 'Question': [{'name': 'attacker.example.com', 'type': 1}]}
        with patch.object(audit, '_throttle'), patch.object(audit, '_request', return_value=(200, json.dumps(result).encode(), 'application/dns-json')):
            with self.assertRaises(ValueError):
                audit.doh_public_addresses('official.example.edu.cn')

    def test_doh_unrelated_answer_rejected(self):
        result = {'Status': 0, 'Question': [{'name': 'official.example.edu.cn', 'type': 1}], 'Answer': [{'name': 'attacker.example.com', 'type': 1, 'data': '8.8.8.8'}]}
        with patch.object(audit, '_throttle'), patch.object(audit, '_request', return_value=(200, json.dumps(result).encode(), 'application/dns-json')):
            with self.assertRaises(ValueError):
                audit.doh_public_addresses('official.example.edu.cn')

    def test_doh_nonpublic_answers_rejected(self):
        for address in ('10.0.0.1', '198.18.0.1', '127.0.0.1'):
            result = {'Status': 0, 'Question': [{'name': 'official.example.edu.cn', 'type': 1}], 'Answer': [{'name': 'official.example.edu.cn', 'type': 1, 'data': address}]}
            with self.subTest(address=address), patch.object(audit, '_throttle'), patch.object(audit, '_request', return_value=(200, json.dumps(result).encode(), 'application/dns-json')):
                with self.assertRaises(ValueError):
                    audit.doh_public_addresses('official.example.edu.cn')

    def test_doh_redirect_rejected(self):
        with patch.object(audit, '_throttle'), patch.object(audit, '_request', return_value=(302, b'', '')) as request:
            with self.assertRaises(ValueError):
                audit.doh_public_addresses('official.example.edu.cn')
        self.assertEqual(request.call_count, 1)

    def test_doh_is_explicit_no_system_fallback(self):
        with patch.object(audit, 'doh_public_addresses', side_effect=TimeoutError), patch.object(audit, 'public_addresses') as system:
            self.assertEqual(self.fetch(dns_mode='doh')['network'], 'timeout')
        system.assert_not_called()

    def test_system_dns_wait_bounded(self):
        with patch.object(audit.queue.Queue, 'get', side_effect=audit.queue.Empty), patch.object(audit.threading.Thread, 'start'):
            with self.assertRaises(TimeoutError):
                audit.public_addresses('official.example.edu.cn')

    def test_whole_request_watchdog_bounds_slow_headers(self):
        interrupted = threading.Event()
        class FakeSocket:
            def shutdown(self, how):
                interrupted.set()
            def close(self):
                pass
        class SlowHeaders:
            sock = FakeSocket()
            _audit_socket = sock
            def request(self, *args, **kwargs):
                pass
            def getresponse(self):
                if not interrupted.wait(1):
                    raise AssertionError('header watchdog did not fire')
                raise TimeoutError('watchdog closed slow header socket')
            def close(self):
                pass
        started = time.monotonic()
        with patch.object(audit, '_PinnedHTTPS', return_value=SlowHeaders()):
            with self.assertRaises(TimeoutError):
                audit._request(audit.strict_url(URL), '8.8.8.8', (0.02, 0.03), 100)
        self.assertLess(time.monotonic() - started, 0.5)


class DataTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        self.date = '2026-10-11T16:45:47.000Z'
        self.schools = {'entries': [{'id': 'moe:4132010316', 'name': '中国药科大学', 'province': '江苏省', 'level': '本科'}, {'id': 'moe:4100000001', 'name': '示例大学', 'province': '北京', 'level': '本科'}]}
        self.entry = {'endpointId': 'example:academic', 'directoryId': 'moe:4100000001', 'url': 'http://academic.example.edu.cn/login', 'displayName': '教务系统', 'sourceUrl': URL, 'sourceType': 'officialDirect', 'verifiedAt': self.date, 'lastCheckedAt': self.date, 'status': 'verified', 'accessNotes': ['明文 HTTP'], 'evidence': {'method': 'officialPageLink', 'publishedUrl': 'http://academic.example.edu.cn/login', 'relation': '公开链接', 'sourceAvailable': True}}
        self.review = {'approved': True, 'directoryId': self.entry['directoryId'], 'name': '示例大学', 'sourceHost': 'official.example.edu.cn', 'targetHost': 'academic.example.edu.cn', 'sourceUrl': URL, 'targetUrl': self.entry['url'], 'pageSha256': 'a' * 64, 'linkText': '教务系统', 'checkedAt': self.date, 'evidenceFile': 'evidence.json', 'reviewedBy': 'synthetic-test'}
        self.observed = {'network': 'source_page_200', 'sourceUrl': URL, 'pageSha256': 'a' * 64, 'identityMatched': True, 'schoolIdentityLiteral': '示例大学', 'links': [{'label': '教务系统', 'url': self.entry['url']}]}
        audit.write_json(self.root / 'evidence.json', self.observed)
        self.baseline = {'schemaVersion': 1, 'count': 0, 'integrity': {'algorithm': 'fnv1a32-canonical-json', 'value': audit.integrity([])}, 'entries': [], 'generatedAt': self.date, 'datasetVersion': '2026-10-12.1', 'sourceDescription': 'test'}
        self.record = {'entry': self.entry, 'review': self.review}

    def tearDown(self):
        self.temp.cleanup()

    def build(self, records=None):
        return audit.rebuild(self.baseline, {'records': records or [self.record]}, self.schools, root=self.root)

    def test_deterministic_rebuild_and_pins(self):
        result, diff, pins = self.build()
        self.assertEqual((result, diff, pins), self.build())
        self.assertEqual(result['integrity']['value'], audit.integrity(result['entries']))
        self.assertEqual(pins[self.entry['directoryId']], ['academic.example.edu.cn', 'official.example.edu.cn'])

    def test_invalid_foreign_key(self):
        self.entry['directoryId'] = 'moe:9999999999'
        with self.assertRaises(ValueError):
            self.build()

    def test_unapproved_cannot_enter(self):
        self.review['approved'] = False
        with self.assertRaises(ValueError):
            self.build()

    def test_forged_target_cannot_enter(self):
        self.entry['url'] += '/guessed'
        self.entry['evidence']['publishedUrl'] = self.entry['url']
        self.review['targetUrl'] = self.entry['url']
        with self.assertRaises(ValueError):
            self.build()

    def test_source_missing_cannot_enter(self):
        self.entry['sourceUrl'] = ''
        with self.assertRaises(ValueError):
            self.build()

    def test_unreviewed_host_cannot_enter(self):
        self.review['sourceHost'] = 'lookalike.example.edu.cn'
        with self.assertRaises(ValueError):
            self.build()

    def test_hash_mismatch_cannot_enter(self):
        self.review['pageSha256'] = 'b' * 64
        with self.assertRaises(ValueError):
            self.build()

    def test_missing_identity_cannot_enter(self):
        self.observed['identityMatched'] = False
        audit.write_json(self.root / 'evidence.json', self.observed)
        with self.assertRaises(ValueError):
            self.build()

    def test_wrong_institution_same_source_rejected(self):
        self.observed['schoolIdentityLiteral'] = '另一大学'
        audit.write_json(self.root / 'evidence.json', self.observed)
        with self.assertRaises(ValueError):
            self.build()

    def test_failed_source_cannot_enter(self):
        self.observed['network'] = 'timeout'
        audit.write_json(self.root / 'evidence.json', self.observed)
        with self.assertRaises(ValueError):
            self.build()

    def test_duplicate_url_rejected(self):
        other = copy.deepcopy(self.record)
        other['entry']['endpointId'] = 'another:academic'
        with self.assertRaises(ValueError):
            self.build([self.record, other])

    def test_url_identity_hostcase_and_defaultport(self):
        self.assertEqual(audit.endpoint_identity('https://ACADEMIC.example.edu.cn:443/%6cogin?x=%7e'), audit.endpoint_identity('https://academic.example.edu.cn/login?x=~'))
        self.assertEqual(audit.endpoint_identity('http://academic.example.edu.cn:80/login'), audit.endpoint_identity('http://academic.example.edu.cn/login'))

    def test_canonical_duplicate_rejected(self):
        other = copy.deepcopy(self.record)
        other['entry']['endpointId'] = 'another:academic'
        url = 'http://ACADEMIC.example.edu.cn:80/login'
        other['entry']['url'] = url
        other['entry']['evidence']['publishedUrl'] = url
        other['review']['targetUrl'] = url
        other['review']['evidenceFile'] = 'other.json'
        observed = copy.deepcopy(self.observed)
        observed['links'][0]['url'] = url
        audit.write_json(self.root / 'other.json', observed)
        with self.assertRaises(ValueError):
            self.build([self.record, other])

    def test_duplicate_review_id_rejected(self):
        with self.assertRaises(ValueError):
            self.build([self.record, copy.deepcopy(self.record)])

    def test_history_original_order_preserved(self):
        existing = copy.deepcopy(self.entry)
        existing.update(endpointId='cpu:original', directoryId='moe:4132010316', sourceUrl='https://jwc.cpu.edu.cn/source.htm', url='http://jsxsd.cpu.edu.cn/original')
        existing['evidence']['publishedUrl'] = existing['url']
        self.baseline['entries'] = [existing]
        self.baseline['count'] = 1
        self.baseline['integrity']['value'] = audit.integrity([existing])
        result, diff, _ = self.build()
        self.assertEqual(result['entries'][0], existing)
        self.assertEqual(diff['removedEndpointIds'], [])
        self.assertEqual(diff['modifiedEndpointIds'], [])

    def test_review_same_name_wrong_id_rejected(self):
        self.review['directoryId'] = 'moe:4132010316'
        with self.assertRaises(ValueError):
            self.build()

    def test_unsafe_evidence_path_rejected(self):
        self.review['evidenceFile'] = '../outside.json'
        with self.assertRaises(ValueError):
            self.build()

    def test_baseline_integrity_rejected(self):
        self.baseline['integrity']['value'] = 'ffffffff'
        with self.assertRaises(ValueError):
            self.build()

    def test_malformed_and_duplicate_json_rejected(self):
        for contents in ('{', '{"x":1,"x":2}', '{"x":NaN}'):
            (self.root / 'bad.json').write_text(contents)
            with self.assertRaises(ValueError):
                audit.read_json(self.root / 'bad.json')

    def test_pool_exact_identity_and_count(self):
        schools = [{'id': f'moe:{4100000000+i}', 'name': f'学校{i}', 'province': '北京', 'level': '本科'} for i in range(25)]
        pool = {'schools': [dict(s, directoryId=s['id']) for s in schools]}
        self.assertEqual(len(audit.validate_pool(pool, {'entries': schools})), 25)
        pool['schools'][0]['name'] = '伪造名称'
        with self.assertRaises(ValueError):
            audit.validate_pool(pool, {'entries': schools})


class NcpuDocumentReviewTests(unittest.TestCase):
    def test_excerpt_scope_and_exact_published_url_are_required(self):
        records = audit.read_json('tool/school_endpoints/reviewed_supplements.json')['records']
        record = records[0]
        observed = audit.read_json(record['review']['evidenceFile'])
        known = audit.school_map(audit.read_json('assets/school_directory/moe_2026.json'))
        audit.validate_evidence(record, observed, known)
        for key, value in [('hashScope', 'pdfBytes'), ('verifiedExcerpt', 'unrelated'), ('reader', 'guessed')]:
            with self.subTest(key=key):
                changed = dict(observed, **{key: value})
                with self.assertRaises(ValueError):
                    audit.validate_evidence(record, changed, known)

    def test_only_exact_reviewed_public_ip_target_is_allowed(self):
        target = 'http://218.204.129.252:8088/jwglxt'
        self.assertEqual(audit.strict_url(target).hostname, '218.204.129.252')
        for url in [target.replace('8088', '8089'), target + '/', 'http://127.0.0.1/', target.replace('http:', 'https:')]:
            with self.assertRaises(ValueError):
                audit.strict_url(url)
        with self.assertRaises(ValueError):
            audit.strict_url(target, source=True)


if __name__ == '__main__':
    unittest.main()
