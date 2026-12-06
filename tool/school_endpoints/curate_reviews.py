"""Materialize explicit source-review decisions, never auto-promote discovery.

The exact links in curation_choices.json require a reviewer to inspect the full
source metadata and institution/service association. This script only matches
those frozen decisions; rebuild separately validates them before asset output.
"""
import argparse
from pathlib import Path
from urllib.parse import urlsplit

from audit_pipeline import canonical_date, read_json, validate_pool, write_json


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--reviewed-at', required=True, help='Frozen canonical UTC audit timestamp')
    parser.add_argument('--evidence-dir', default='tool/school_endpoints/evidence/doh-20261012')
    parser.add_argument('--output', default='tool/school_endpoints/reviewed_entries.json')
    args = parser.parse_args()
    canonical_date(args.reviewed_at)
    pool = read_json('tool/school_endpoints/survey_pool.json')
    validate_pool(pool, read_json('assets/school_directory/moe_2026.json'))
    schools = {row['name']: row for row in pool['schools']}
    choices = read_json('tool/school_endpoints/curation_choices.json')
    records = []
    for choice in choices['choices']:
        school = schools[choice['name']]
        public_id = school['directoryId']
        evidence_file = Path(args.evidence_dir) / (public_id.replace(':', '_') + '.json')
        observed = read_json(evidence_file)
        if (observed.get('network') != 'source_page_200' or
            observed.get('identityMatched') is not True or
            observed.get('schoolIdentityLiteral') != school['name'] or
            {'label': choice['label'], 'url': choice['url']} not in observed['links']):
            raise ValueError('explicit curation choice lacks exact official source observation')
        if args.reviewed_at < observed['observedAt']:
            raise ValueError('review predates source observation')
        endpoint_id = choice['slot'] if choice['slot'].startswith('cpu:') else public_id + ':' + choice['slot']
        entry = dict(endpointId=endpoint_id, directoryId=public_id,
            url=choice['url'], displayName=choice['label'], sourceUrl=observed['sourceUrl'],
            sourceType='officialDirect', verifiedAt=args.reviewed_at,
            lastCheckedAt=args.reviewed_at, status='verified', accessNotes=choice['notes'],
            evidence=dict(method='officialPageLink', publishedUrl=choice['url'],
                relation='官方页面明确发布该校教务链接；标签：' + choice['label'] +
                    '；页面SHA-256 ' + observed['pageSha256'], sourceAvailable=True))
        review = dict(approved=True, directoryId=public_id, name=school['name'],
            sourceHost=urlsplit(observed['sourceUrl']).hostname,
            targetHost=urlsplit(choice['url']).hostname, sourceUrl=observed['sourceUrl'],
            targetUrl=choice['url'], pageSha256=observed['pageSha256'],
            linkText=choice['label'], checkedAt=args.reviewed_at,
            evidenceFile=evidence_file.as_posix(), reviewedBy=choices['reviewer'],
            sourceTitle=observed['sourceTitle'] or choice.get('title', ''),
            sourcePublishedAt=observed.get('publishedAt'),
            httpCheckedAt=observed['httpCheckedAt'],
            accessEvidence=choice.get('accessEvidence'),
            associationDecision='已逐条审核校方身份、明确服务链接与适用层次；未请求登录目标',
            login='unverified', protocol='unverified', importResult='unverified')
        if not review['sourceTitle']:
            raise ValueError('source title requires explicit reviewer metadata')
        records.append({'entry': entry, 'review': review})
    result = {
        'generatedAt': args.reviewed_at, 'datasetVersion': '2026-10-12.2',
        'sourceDescription': 'DATA-02：25所调查池逐条核验官方公开来源；正式目录仅收录具有准确链接与学校关联证据的入口，verified只证明来源，登录、协议与导入均未验证；保留原中国药科大学两条记录。',
        'records': records}
    # Separately frozen document reviews retain their observation/review dates.
    supplements = Path('tool/school_endpoints/reviewed_supplements.json')
    if supplements.exists():
        additional = read_json(supplements)
        result.update({key: additional[key] for key in ('generatedAt', 'datasetVersion', 'sourceDescription')})
        result['records'].extend(additional['records'])
    write_json(args.output, result)
    print('explicit reviewed additions:', len(records))


if __name__ == '__main__':
    main()
