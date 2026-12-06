"""Join retained source observations with explicit final dispositions.

No network requests and no changes to production data; classification decisions
are reviewed input, while counts and the complete coverage table are derived.
"""
from collections import Counter
from pathlib import Path

from audit_pipeline import read_json, write_json

DECISIONS = {
    '温州职业技术大学': ('ambiguous_target', '公开导航的教务登录链接仍指向导航栏目自身；未取得可区分用途的具体系统链接。'),
    '石家庄学院': ('insufficient_evidence', '导航链接为2022年系统说明页；本轮没有满足严格实际href审核的完整登录目标，不补猜协议。'),
    '山东大学': ('ambiguous_target', '智慧教学服务平台链接明确，但其是否为本人课表教务管理入口、适用范围尚未取得充分说明，不按主机wh推定校区。'),
    '哈尔滨工业大学': ('outdated_reference', '本科教学平台位于老网站栏目且未给出现行系统链接；历史通知不能替代现行入口证据。'),
    '东北农业大学': ('insufficient_evidence', '2021年通知正文有学生网址，2023年通知提及SSO；尚缺当前准确发布href的审核证据，不把教师VPN条件扩大到学生。'),
    '武汉大学': ('outdated_reference', '2022年新闻网正文有本科教务网址，但缺当前来源导航实际href证据，不以旧正文直接收录。'),
    '南昌工学院': ('ambiguous_target', '来源返回重定向；未跟随新主机，须先单独核对新源归属。'),
}


def main():
    pool = read_json('tool/school_endpoints/survey_pool.json')
    catalog = read_json('assets/school_endpoints/catalog.json')
    reviewed = read_json('tool/school_endpoints/reviewed_entries.json')
    plans = {r['directoryId']: r for file in ['discovery_a.json', 'discovery_b.json']
             for r in read_json('tool/school_endpoints/' + file)}
    coverage = []
    for school in pool['schools']:
        public_id = school['directoryId']
        path = 'tool/school_endpoints/evidence/doh-20261012/' + public_id.replace(':', '_') + '.json'
        observed = read_json(path)
        entries = [e for e in catalog['entries'] if e['directoryId'] == public_id]
        if entries:
            disposition, gap = 'verified', '仅来源已核验；实际目标网络/登录/协议/导入均未验证。'
        elif school['name'] in DECISIONS:
            disposition, gap = DECISIONS[school['name']]
        else:
            if observed['network'] not in ['timeout', 'http_error', 'connection_error', 'tls_error', 'dns_error']:
                raise ValueError('nonverified school requires explicit disposition')
            disposition, gap = 'source_unreachable', '本轮安全请求失败；不归因于学校或推断入口已撤销。'
        followup = 'tool/school_endpoints/evidence/followup-20261012/' + public_id.replace(':', '_') + '.json'
        row = dict(school, sourceUrl=observed['sourceUrl'],
            sourceTitle=observed['sourceTitle'] or plans[public_id].get('sourceTitle') or None,
            sourcePublishedAt=observed.get('publishedAt') or plans[public_id].get('publishedAt'),
            observedAt=observed['observedAt'], httpCheckedAt=observed['httpCheckedAt'],
            reviewedAt=reviewed['generatedAt'], result=disposition,
            network=observed['network'], httpStatus=observed.get('httpStatus'),
            actualError=observed['reason'] if observed['network'] != 'source_page_200' else None,
            evidenceGap=gap, pageSha256=observed.get('pageSha256'), evidenceFile=path,
            systemDnsAttempt='tool/school_endpoints/evidence/system-dns-blocked/' + public_id.replace(':', '_') + '.json',
            followupEvidence=followup if Path(followup).exists() else None,
            laterRecheckEvidence='tool/school_endpoints/evidence/recheck-20261012/cpu-original-check.json'
                if school['name'] == '中国药科大学' else None,
            endpoints=[dict(endpointId=e['endpointId'], url=e['url'], sourceUrl=e['sourceUrl'],
                verifiedAt=e['verifiedAt'], lastCheckedAt=e['lastCheckedAt'],
                accessNotes=e['accessNotes'], status=e['status']) for e in entries],
            candidateUrls=plans[public_id].get('links', []) if not entries else [],
            publicAccessNotes=observed['accessNotes'],
            proposedRecheck='2026-11-11' if entries else '2026-10-19',
            recheckMethod='仅重核官方公开来源、明确链接与学校归属；不请求登录表单或使用账号。',
            login='unverified', protocol='unverified', importResult='unverified')
        coverage.append(row)
    result = dict(task='TASK-HUIKE-SCHOOL-ENDPOINT-DATA-02',
        reviewedAt=reviewed['generatedAt'], investigatedSchools=len(coverage),
        verifiedSchools=sum(r['result'] == 'verified' for r in coverage),
        productionEndpoints=catalog['count'], newEndpoints=catalog['count'] - 2,
        resultCounts=dict(Counter(r['result'] for r in coverage)),
        networkCounts=dict(Counter(r['network'] for r in coverage)),
        schools=coverage)
    write_json('tool/school_endpoints/survey_results.json', result)
    lines = ['# DATA-02 高校覆盖与失败清单', '',
        '分类只描述调查结果，与生产 verified/unknown/revoked 枚举独立。时间为 UTC；未执行真实登录或课程导入。', '',
        '| 学校 | 公共ID | 省份/层次 | 官方候选来源 | 已核验入口 | 结果 | 核验时间 | 访问条件/证据缺口 |',
        '| --- | --- | --- | --- | --- | --- | --- | --- |']
    for row in coverage:
        urls = '<br>'.join(e['url'] for e in row['endpoints']) or '—'
        notes = '；'.join(n for e in row['endpoints'] for n in e['accessNotes']) or row['evidenceGap']
        values = [row['name'], row['directoryId'], row['province'] + '/' + row['level'],
                  row['sourceUrl'], urls, row['result'], row['reviewedAt'], notes]
        lines.append('| ' + ' | '.join(v.replace('|', '\\|').replace('\n', ' ') for v in values) + ' |')
    Path('tool/school_endpoints/coverage.md').write_text('\n'.join(lines) + '\n', encoding='utf-8')
    print({k: v for k, v in result.items() if k != 'schools'})


if __name__ == '__main__':
    main()
