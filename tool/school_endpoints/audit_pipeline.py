"""Build-time provenance audit. Network discovery never approves production data.

Only manually allowed HTTPS source hosts are fetched. All DNS answers must be
global; TLS connects to a validated, pinned address using the original SNI/Host.
No proxy environment, redirects, cookies, authentication or target requests.
Evidence contains hashes and short public service labels, never raw HTML.
"""
import argparse
import copy
import hashlib
import http.client
import ipaddress
import json
import queue
import re
import socket
import ssl
import threading
import time
from datetime import datetime, timezone
from pathlib import Path
from urllib.parse import urljoin, urlsplit, unquote, quote

from bs4 import BeautifulSoup

MAX_BODY = 2 * 1024 * 1024
INTERVAL = 1.0
_lock = threading.Lock()
_last_request = 0.0


def utc_now():
    return datetime.now(timezone.utc).isoformat(timespec='milliseconds').replace('+00:00', 'Z')


def strict_url(raw, *, source=False):
    if not isinstance(raw, str) or raw != raw.strip() or not raw:
        raise ValueError('invalid_url')
    if re.search(r'[\x00-\x20\x7f\\]', raw) or re.search(r'%(?![0-9a-fA-F]{2})', raw):
        raise ValueError('invalid_url_characters')
    if re.search(r'[\x00-\x20\x7f\\]', unquote(raw)):
        raise ValueError('encoded_url_control')
    parsed = urlsplit(raw)
    if parsed.scheme not in ({'https'} if source else {'https', 'http'}):
        raise ValueError('invalid_scheme')
    if not parsed.netloc or '@' in parsed.netloc or parsed.fragment:
        raise ValueError('userinfo_or_fragment')
    host = parsed.hostname or ''
    if len(host) > 253 or len(host.split('.')) < 2 or any(
            not re.fullmatch(r'[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?', label)
            for label in host.split('.')):
        raise ValueError('invalid_host')
    try:
        ipaddress.ip_address(host)
    except ValueError:
        pass
    else:
        # Exact public endpoint published by NCPU; never allow IP source fetches.
        if source or raw != 'http://218.204.129.252:8088/jwglxt':
            raise ValueError('ip_literal')
    port = parsed.port
    if port is not None and (port < 1 or port > 65535):
        raise ValueError('invalid_port')
    if source and port not in (None, 443):
        raise ValueError('nonstandard_source_port')
    # Public source queries must never transport credentials or transient sessions.
    if re.search(r'(?:token|password|passwd|cookie|session|ticket|credential|authorization|userid|username|sid)=',
                 unquote(parsed.query), re.I):
        raise ValueError('sensitive_query')
    return parsed


def endpoint_identity(raw):
    """Comparison only; never rewrite an exact officially published URL."""
    parsed = strict_url(raw)
    port = parsed.port or (443 if parsed.scheme == 'https' else 80)
    def normalize(value):
        def escaped(match):
            character = chr(int(match.group(0)[1:], 16))
            return character if character in 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~' else match.group(0).upper()
        return quote(re.sub(r'%[0-9a-fA-F]{2}', escaped, value), safe="/%:@!$&'()*+,;=-._~?")
    return (parsed.scheme, parsed.hostname.lower(), port,
            normalize(parsed.path), normalize(parsed.query))


def public_addresses(host):
    # getaddrinfo has no portable timeout. A daemon worker bounds caller wait;
    # a stalled OS lookup is never used later and never triggers a request.
    output = queue.Queue(maxsize=1)
    def resolve():
        try:
            output.put((True, socket.getaddrinfo(host, 443, type=socket.SOCK_STREAM)))
        except Exception as error:
            output.put((False, error))
    threading.Thread(target=resolve, daemon=True).start()
    try:
        success, answers = output.get(timeout=5)
    except queue.Empty:
        raise TimeoutError('dns_timeout') from None
    if not success:
        raise answers
    addresses = sorted({row[4][0] for row in answers})
    if not addresses or any(not ipaddress.ip_address(value).is_global for value in addresses):
        raise ValueError('nonpublic_dns_answer')
    return addresses


def doh_public_addresses(host):
    """Explicit public resolver, fixed bootstrap IP, verified TLS, no fallback.

    Useful on TUN fake-IP hosts. Does not trust TUN DNS or disable certificate
    checks. Queries contain only the already manually allowed source hostname.
    """
    addresses = set()
    for kind in (1, 28):
        parsed = urlsplit(f'https://cloudflare-dns.com/dns-query?name={host}&type={kind}')
        _throttle()
        status, body, _ = _request(parsed, '1.1.1.1', (3, 5), 65536,
                                  extra_headers={'Accept': 'application/dns-json'})
        if status != 200:
            raise ValueError('doh_http_failure')
        result = json.loads(body)
        if not isinstance(result, dict):
            raise ValueError('doh_invalid_json_shape')
        questions = result.get('Question')
        if (result.get('Status') != 0 or not isinstance(questions, list) or len(questions) != 1
                or not isinstance(questions[0], dict)
                or questions[0].get('name', '').rstrip('.').lower() != host
                or questions[0].get('type') != kind or result.get('TC') is True):
            raise ValueError('doh_question_or_status_mismatch')
        answer = result.get('Answer', [])
        if not isinstance(answer, list) or any(not isinstance(item, dict) for item in answer):
            raise ValueError('doh_invalid_answer_shape')
        chain = {host.rstrip('.').lower()}
        # Accept only a bounded CNAME chain rooted at the exact queried host.
        for _ in range(8):
            expanded = set(chain)
            for item in answer:
                if item.get('type') == 5 and item.get('name', '').rstrip('.').lower() in chain:
                    target = item.get('data', '').rstrip('.').lower()
                    strict_url('https://' + target + '/', source=True)
                    expanded.add(target)
            if expanded == chain:
                break
            chain = expanded
        else:
            raise ValueError('doh_cname_chain_too_long')
        for item in answer:
            owner = item.get('name', '').rstrip('.').lower()
            if owner not in chain or item.get('type') not in (1, 5, 28):
                raise ValueError('doh_unrelated_answer')
            if item['type'] in (1, 28):
                address = ipaddress.ip_address(item['data'])
                if not address.is_global or address.version != (4 if item['type'] == 1 else 6):
                    raise ValueError('nonpublic_dns_answer')
                addresses.add(str(address))
    if not addresses:
        raise ValueError('doh_no_public_address')
    # Prefer IPv4 for host environments lacking IPv6 routing, not hidden retries.
    return sorted(addresses, key=lambda value: (ipaddress.ip_address(value).version, value))


def _throttle():
    global _last_request
    with _lock:
        delay = INTERVAL - (time.monotonic() - _last_request)
        if delay > 0:
            time.sleep(delay)
        _last_request = time.monotonic()


class _PinnedHTTPS(http.client.HTTPSConnection):
    def __init__(self, host, address, connect_timeout, read_timeout):
        super().__init__(host, port=443, timeout=connect_timeout, context=ssl.create_default_context())
        self.address, self.read_timeout = address, read_timeout

    def connect(self):
        raw = socket.create_connection((self.address, 443), self.timeout)
        try:
            self.sock = self._context.wrap_socket(raw, server_hostname=self.host)
            self._audit_socket = self.sock
            self.sock.settimeout(self.read_timeout)
        except BaseException:
            raw.close()
            raise


def _request(parsed, address, timeout, maximum, extra_headers=None):
    connection = _PinnedHTTPS(parsed.hostname, address, *timeout)
    deadline = time.monotonic() + sum(timeout)
    def abort():
        # Inactivity timeouts alone do not bound slow-drip response headers.
        active = getattr(connection, '_audit_socket', None) or connection.sock
        if active is not None:
            try:
                active.shutdown(socket.SHUT_RDWR)
            except OSError:
                pass
            active.close()
    watchdog = threading.Timer(sum(timeout), abort)
    watchdog.daemon = True
    watchdog.start()
    try:
        path = parsed.path or '/'
        if parsed.query:
            path += '?' + parsed.query
        headers = {'Host': parsed.hostname, 'User-Agent': 'Huike-public-source-audit/2',
                   'Accept-Encoding': 'identity'}
        headers.update(extra_headers or {})
        connection.request('GET', path, headers=headers)
        response = connection.getresponse()
        status = response.status
        if status != 200:
            return status, b'', response.getheader('Content-Type', '')
        length = response.getheader('Content-Length')
        if length and int(length) > maximum:
            raise ValueError('body_too_large')
        # Absolute body deadline prevents a slow stream from extending the audit.
        deadline = min(deadline, time.monotonic() + timeout[1])
        chunks, size = [], 0
        while True:
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                raise TimeoutError('body_deadline')
            if connection.sock:
                connection.sock.settimeout(min(timeout[1], remaining))
            chunk = response.read1(min(65536, maximum + 1 - size))
            if not chunk:
                break
            chunks.append(chunk)
            size += len(chunk)
            if size > maximum:
                raise ValueError('body_too_large')
        return status, b''.join(chunks), response.getheader('Content-Type', '')
    finally:
        watchdog.cancel()
        connection.close()


def extract_public_metadata(body, url, school_identity_literal=None):
    soup = BeautifulSoup(body, 'html.parser')
    for tag in soup(['script', 'style']):
        tag.decompose()
    text = soup.get_text(' ', strip=True)
    identity = bool(school_identity_literal and school_identity_literal in text)
    title = soup.title.get_text(' ', strip=True) if soup.title else ''
    # A title is retained only when it identifies the reviewed institution.
    safe_title = title[:180] if school_identity_literal and school_identity_literal in title else ''
    links = []
    for anchor in soup.find_all('a', href=True):
        label = anchor.get_text(' ', strip=True)
        # Avoid persisting arbitrary names/notices/telephone numbers from a page.
        if not (0 < len(label) <= 60 and re.search(r'教务|教学|本科生|统一.*认证|服务大厅|办事大厅|学生.*系统|课表|课程|选课|入口|VPN|身份认证', label, re.I)):
            continue
        if re.search(r'\d{5,}|@|名单|公示|通讯录|获奖|联系电话', label):
            continue
        target = urljoin(url, anchor['href'])
        try:
            strict_url(target)
        except (ValueError, UnicodeError):
            continue
        item = {'label': label, 'url': target}
        if item not in links:
            links.append(item)
    published = None
    for key in ('publishdate', 'pubdate', 'date', 'article:published_time'):
        tag = soup.find('meta', attrs={'name': re.compile('^' + re.escape(key) + '$', re.I)})
        if tag is None:
            tag = soup.find('meta', attrs={'property': key})
        value = tag.get('content', '') if tag else ''
        match = re.search(r'\b(20\d{2})[-/](\d{1,2})[-/](\d{1,2})\b', value)
        if match:
            try:
                published = datetime(*map(int, match.groups())).date().isoformat()
            except ValueError:
                pass
            if published:
                break
    notes = []
    if re.search(r'校园网|校内网', text):
        notes.append('公开页面提及校园网；具体适用入口须人工确认')
    if re.search(r'VPN', text, re.I):
        notes.append('公开页面提及VPN；具体适用入口须人工确认')
    return {'sourceTitle': safe_title, 'publishedAt': published,
            'identityMatched': identity, 'schoolIdentityLiteral': school_identity_literal,
            'pageSha256': hashlib.sha256(body).hexdigest(), 'links': links,
            'accessNotes': notes}


def safe_fetch(url, allowed_source_hosts, *, school_identity_literal=None,
               timeout=(5, 10), max_body_bytes=MAX_BODY, retries=0, dns_mode='system'):
    result = {'sourceUrl': url, 'observedAt': utc_now(), 'httpCheckedAt': None,
              'sourceTitle': '', 'publishedAt': None, 'links': [],
              'network': 'unknown', 'status': 'insufficient_evidence',
              'reason': '', 'proposedRecheck': '复核学校官方公开来源与明确教务链接',
              'accessNotes': [], 'targetsFetched': False, 'redirectsFollowed': False,
              'login': 'unverified', 'protocol': 'unverified', 'import': 'unverified'}
    result['dnsMode'] = dns_mode
    if not (0 <= retries <= 1 and len(timeout) == 2 and 0 < timeout[0] <= 5
            and 0 < timeout[1] <= 10 and 0 < max_body_bytes <= MAX_BODY):
        raise ValueError('unsafe_request_bounds')
    if dns_mode not in {'system', 'doh'}:
        raise ValueError('unsupported_dns_policy')
    try:
        parsed = strict_url(url, source=True)
        if parsed.hostname not in set(allowed_source_hosts):
            raise ValueError('unreviewed_source_host')
        for attempt in range(retries + 1):
            try:
                addresses = (doh_public_addresses if dns_mode == 'doh' else public_addresses)(parsed.hostname)
                result['dnsPublicAddresses'] = addresses
                _throttle()
                result['httpCheckedAt'] = utc_now()
                status, body, content_type = _request(parsed, addresses[0], timeout, max_body_bytes)
                result['httpStatus'] = status
                if 300 <= status < 400:
                    result.update(network='redirect_not_followed', status='ambiguous_target', reason='source_redirect_requires_separate_review')
                elif status != 200:
                    result.update(network='http_error', status='source_unreachable', reason=f'http_{status}')
                elif 'html' not in content_type.lower():
                    result.update(network='unsupported_content', reason='html_source_required')
                else:
                    result.update(extract_public_metadata(body, url, school_identity_literal))
                    result.update(network='source_page_200', reason='manual_review_required')
                break
            except (TimeoutError, socket.timeout):
                if attempt == retries:
                    result.update(network='timeout', status='source_unreachable', reason='bounded_timeout')
            except ssl.SSLError:
                result.update(network='tls_error', status='source_unreachable', reason='tls_certificate_or_handshake')
                break
            except socket.gaierror:
                result.update(network='dns_error', status='source_unreachable', reason='dns_resolution_failed')
                break
            except (OSError, http.client.HTTPException):
                result.update(network='connection_error', status='source_unreachable', reason='connection_failed')
                break
    except (ValueError, UnicodeError) as error:
        result.update(network='rejected', status='rejected', reason=str(error))
    return result


def integrity(entries):
    encoded = json.dumps(entries, ensure_ascii=False, sort_keys=True, separators=(',', ':'), allow_nan=False).encode('utf-8')
    value = 0x811c9dc5
    for byte in encoded:
        value = ((value ^ byte) * 0x01000193) & 0xffffffff
    return f'{value:08x}'


def canonical_date(value):
    if not isinstance(value, str) or not re.fullmatch(r'\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z', value):
        raise ValueError('invalid_utc_date')
    return datetime.fromisoformat(value.replace('Z', '+00:00'))


def school_map(catalog):
    return {row.get('id', row.get('directoryId')): row for row in catalog['entries']}


def validate_pool(pool, catalogschools):
    known = school_map(catalogschools)
    rows = pool['schools']
    if not 20 <= len(rows) <= 30:
        raise ValueError('sample_count_out_of_range')
    seen = set()
    for row in rows:
        identity = row['directoryId']
        actual = known.get(identity)
        if identity in seen or actual is None or any(row.get(key) != actual.get(key) for key in ('name', 'province', 'level')):
            raise ValueError('invalid_sample_identity')
        seen.add(identity)
    return rows


def validate_entry(entry, known):
    identity = entry['directoryId']
    if identity not in known or not re.fullmatch(r'moe:\d{10}', identity):
        raise ValueError('invalid_foreign_key')
    if not re.fullmatch(r'[a-z0-9][a-z0-9._:-]{0,127}', entry['endpointId']):
        raise ValueError('invalid_endpoint_id')
    strict_url(entry['url'])
    strict_url(entry['sourceUrl'], source=True)
    for key in ('displayName',):
        if not isinstance(entry[key], str) or not entry[key] or entry[key] != entry[key].strip():
            raise ValueError('invalid_entry_text')
    checked = canonical_date(entry['lastCheckedAt'])
    verified = canonical_date(entry['verifiedAt']) if entry['verifiedAt'] is not None else None
    if checked > datetime.now(timezone.utc) or verified and verified > checked:
        raise ValueError('invalid_chronology')
    if entry['status'] not in {'verified', 'unknown', 'revoked'} or entry['sourceType'] not in {'officialDirect', 'officialLinked', 'candidate', 'withdrawn'}:
        raise ValueError('invalid_status')
    if entry['status'] == 'unknown' and verified or entry['sourceType'] == 'withdrawn' and entry['status'] != 'revoked':
        raise ValueError('conflicting_status')
    if not isinstance(entry['accessNotes'], list) or any(not isinstance(note, str) or not note.strip() for note in entry['accessNotes']):
        raise ValueError('invalid_notes')
    evidence = entry['evidence']
    if not isinstance(evidence.get('sourceAvailable'), bool):
        raise ValueError('invalid_source_availability')
    if entry['status'] == 'verified' and (not verified or entry['sourceType'] not in {'officialDirect', 'officialLinked'} or evidence['method'] not in {'officialPageLink', 'officialDocumentUrl'} or evidence['publishedUrl'] != entry['url'] or not evidence['relation']):
        raise ValueError('insufficient_verified_evidence')


def validate_evidence(record, observed, known):
    entry, review = record['entry'], record['review']
    validate_entry(entry, known)
    if review.get('approved') is not True or not review.get('reviewedBy'):
        raise ValueError('manual_approval_required')
    school = known[entry['directoryId']]
    if review['directoryId'] != entry['directoryId'] or review['name'] != school['name']:
        raise ValueError('review_school_mismatch')
    for key, actual in [('sourceUrl', entry['sourceUrl']), ('targetUrl', entry['url'])]:
        if review[key] != actual:
            raise ValueError('review_url_mismatch')
    if review['sourceHost'] != strict_url(entry['sourceUrl'], source=True).hostname or review['targetHost'] != strict_url(entry['url']).hostname:
        raise ValueError('review_host_mismatch')
    document = entry['evidence']['method'] == 'officialDocumentUrl'
    if observed.get('network') != ('source_document_read' if document else 'source_page_200') or observed.get('sourceUrl') != entry['sourceUrl']:
        raise ValueError('source_observation_missing')
    if document:
        excerpt = observed.get('verifiedExcerpt', '')
        if (observed.get('hashScope') != 'verifiedExcerptUtf8'
                or observed.get('reader') != 'web.open'
                or not isinstance(observed.get('pageIndex'), int)
                or review['name'] not in excerpt or entry['url'] not in excerpt
                or hashlib.sha256(excerpt.encode('utf-8')).hexdigest() != observed.get('pageSha256')):
            raise ValueError('invalid_document_excerpt')
    if not re.fullmatch(r'[0-9a-f]{64}', review['pageSha256']) or review['pageSha256'] != observed.get('pageSha256'):
        raise ValueError('source_hash_mismatch')
    literal = observed.get('schoolIdentityLiteral', '')
    reviewed_literal = review.get('schoolIdentityLiteral', review['name'])
    if (observed.get('identityMatched') is not True or not literal
            or literal != reviewed_literal or review['name'] not in reviewed_literal):
        raise ValueError('source_identity_missing')
    if {'label': review['linkText'], 'url': entry['url']} not in observed.get('links', []):
        raise ValueError('published_link_missing')
    canonical_date(review['checkedAt'])
    if entry['lastCheckedAt'] != review['checkedAt']:
        raise ValueError('review_date_mismatch')
    return review


def read_json(path):
    def unique(pairs):
        result = {}
        for key, value in pairs:
            if key in result:
                raise ValueError('duplicate_json_key')
            result[key] = value
        return result
    return json.loads(Path(path).read_text(encoding='utf-8'), object_pairs_hook=unique,
                      parse_constant=lambda _: (_ for _ in ()).throw(ValueError('nonfinite_json')))


def rebuild(baseline, reviewed, catalogschools, *, root=Path('.')):
    if baseline['schemaVersion'] != 1 or baseline['count'] != len(baseline['entries']) or baseline['integrity'] != {'algorithm': 'fnv1a32-canonical-json', 'value': integrity(baseline['entries'])}:
        raise ValueError('invalid_baseline')
    known = school_map(catalogschools)
    entries = copy.deepcopy(baseline['entries'])
    pins = {}
    records = reviewed['records'] if isinstance(reviewed, dict) else reviewed
    reviewed_ids = set()
    for record in sorted(records, key=lambda r: (r['entry']['directoryId'], r['entry']['endpointId'])):
        if record['entry']['endpointId'] in reviewed_ids:
            raise ValueError('duplicate_reviewed_endpoint_id')
        reviewed_ids.add(record['entry']['endpointId'])
        evidence_path = (Path(root) / record['review']['evidenceFile']).resolve()
        workspace = Path(root).resolve()
        if not evidence_path.is_relative_to(workspace):
            raise ValueError('evidence_path_outside_workspace')
        review = validate_evidence(record, read_json(evidence_path), known)
        entry = copy.deepcopy(record['entry'])
        found = next((row for row in entries if row['endpointId'] == entry['endpointId']), None)
        if found:
            if found != entry:
                raise ValueError('baseline_record_mutation')
        else:
            entries.append(entry)
        pins.setdefault(entry['directoryId'], set()).add(review['sourceHost'])
        if entry['sourceType'] == 'officialDirect':
            pins[entry['directoryId']].add(review['targetHost'])
    # Historical CPU provenance remains explicit rather than inferred from domain.
    for row in baseline['entries']:
        validate_entry(row, known)
        if row['directoryId'] != 'moe:4132010316' or strict_url(row['sourceUrl'], source=True).hostname != 'jwc.cpu.edu.cn' or strict_url(row['url']).hostname != 'jsxsd.cpu.edu.cn':
            raise ValueError('unreviewed_historical_host')
        pins.setdefault(row['directoryId'], set()).update({'jwc.cpu.edu.cn', 'jsxsd.cpu.edu.cn'})
    seen, urls = set(), set()
    for entry in entries:
        validate_entry(entry, known)
        identity = (entry['directoryId'], endpoint_identity(entry['url']))
        if entry['endpointId'] in seen or identity in urls:
            raise ValueError('duplicate_endpoint')
        seen.add(entry['endpointId'])
        urls.add(identity)
    generated = reviewed.get('generatedAt', baseline['generatedAt']) if isinstance(reviewed, dict) else baseline['generatedAt']
    canonical_date(generated)
    version = reviewed.get('datasetVersion', baseline['datasetVersion']) if isinstance(reviewed, dict) else baseline['datasetVersion']
    if not re.fullmatch(r'\d{4}-\d{2}-\d{2}\.\d+', version):
        raise ValueError('invalid_dataset_version')
    result = dict(baseline, entries=entries, count=len(entries), generatedAt=generated, datasetVersion=version)
    if isinstance(reviewed, dict) and reviewed.get('sourceDescription'):
        result['sourceDescription'] = reviewed['sourceDescription']
    result['integrity'] = {'algorithm': 'fnv1a32-canonical-json', 'value': integrity(entries)}
    diff = {'beforeCount': len(baseline['entries']), 'afterCount': len(entries),
            'addedEndpointIds': [r['endpointId'] for r in entries[len(baseline['entries']):]],
            'removedEndpointIds': [], 'modifiedEndpointIds': [], 'baselinePreserved': True}
    return result, diff, {key: sorted(value) for key, value in sorted(pins.items())}


def write_json(path, value):
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    Path(path).write_text(json.dumps(value, ensure_ascii=False, indent=2, allow_nan=False) + '\n', encoding='utf-8')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest='command', required=True)
    fetch = commands.add_parser('fetch')
    fetch.add_argument('--url', required=True)
    fetch.add_argument('--host', action='append', required=True)
    fetch.add_argument('--identity', required=True)
    fetch.add_argument('--output', required=True)
    fetch.add_argument('--dns-mode', choices=['system', 'doh'], default='system')
    build = commands.add_parser('rebuild')
    build.add_argument('--reviewed', default='tool/school_endpoints/reviewed_entries.json')
    build.add_argument('--baseline', default='tool/school_endpoints/catalog_baseline.json')
    build.add_argument('--schools', default='assets/school_directory/moe_2026.json')
    build.add_argument('--pool', default='tool/school_endpoints/survey_pool.json')
    build.add_argument('--output', default='assets/school_endpoints/catalog.json')
    build.add_argument('--diff', default='tool/school_endpoints/catalog_diff.json')
    build.add_argument('--pins', default='tool/school_endpoints/reviewed_host_pins.json')
    build.add_argument('--check', action='store_true')
    args = parser.parse_args()
    if args.command == 'fetch':
        result = safe_fetch(args.url, args.host, school_identity_literal=args.identity,
                            dns_mode=args.dns_mode)
        write_json(args.output, result)
        print(json.dumps({'network': result['network'], 'status': result['status'], 'links': len(result['links'])}))
        return 0 if result['network'] == 'source_page_200' else 1
    schools = read_json(args.schools)
    validate_pool(read_json(args.pool), schools)
    result, diff, pins = rebuild(read_json(args.baseline), read_json(args.reviewed), schools)
    for path, value in ((args.output, result), (args.diff, diff), (args.pins, pins)):
        if args.check:
            if read_json(path) != value:
                raise ValueError('generated_file_mismatch: ' + path)
        else:
            write_json(path, value)
    print(json.dumps(diff))
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
