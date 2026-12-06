"""Preserved CPU exact-link audit using the common SSRF-safe transport."""
import argparse
import json
from audit_pipeline import safe_fetch, write_json

SOURCE = 'https://jwc.cpu.edu.cn/4c/ca/c841a85194/page.htm'
EXPECTED = {
    '新版教务平台登录': 'http://jsxsd.cpu.edu.cn/zgykdx/tyrz.jsp',
    '无统一认证账号登陆入口': 'http://jsxsd.cpu.edu.cn/zgykdx/',
}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--output', required=True)
    parser.add_argument('--dns-mode', choices=['system', 'doh'], default='system')
    args = parser.parse_args()
    result = safe_fetch(SOURCE, {'jwc.cpu.edu.cn'},
                        school_identity_literal='中国药科大学教务处', dns_mode=args.dns_mode)
    result['directoryId'] = 'moe:4132010316'
    result['checkedAt'] = result['observedAt']
    if result['network'] == 'source_page_200':
        matches = [item for item in result['links'] if item['label'] in EXPECTED]
        if not result['identityMatched'] or len(matches) != len(EXPECTED) or any(
                item['url'] != EXPECTED[item['label']] for item in matches):
            result.update(network='source_validation_failed', reason='published_links_or_identity_changed')
        else:
            result.update(links=matches, identity='中国药科大学教务处',
                          sourceEvidence='officialPageLink')
    write_json(args.output, result)
    print(json.dumps({'network': result['network'], 'links': len(result['links'])}))
    return 0 if result['network'] == 'source_page_200' else 1


if __name__ == '__main__':
    raise SystemExit(main())
