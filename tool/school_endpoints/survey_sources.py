"""Replay the manually selected source plans; discovery does not approve data.

One source request per school, plus bounded DNS requests in explicit DoH mode.
Each execution has a new history directory and never overwrites older failures.
"""
import argparse
from collections import Counter
from pathlib import Path
from urllib.parse import urlsplit

from audit_pipeline import read_json, safe_fetch, utc_now, validate_pool, write_json


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--dns-mode', choices=['system', 'doh'], default='system')
    parser.add_argument('--plans', nargs='+', default=[
        'tool/school_endpoints/discovery_a.json',
        'tool/school_endpoints/discovery_b.json'])
    parser.add_argument('--output-dir', required=True)
    parser.add_argument('--only', nargs='*', help='Exact public IDs for a bounded recheck')
    args = parser.parse_args()
    schools = read_json('assets/school_directory/moe_2026.json')
    pool = read_json('tool/school_endpoints/survey_pool.json')
    validate_pool(pool, schools)
    known = {row['directoryId']: row for row in pool['schools']}
    plans = [row for file in args.plans for row in read_json(file)]
    if len(plans) != len(known) or {r['directoryId'] for r in plans} != set(known):
        raise ValueError('source plans must exactly cover the pool without duplicates')
    for row in plans:
        if row['name'] != known[row['directoryId']]['name']:
            raise ValueError('source plan school mismatch')
    if args.only and not set(args.only).issubset(known):
        raise ValueError('unknown recheck school ID')
    destination = Path(args.output_dir)
    # Require a new directory, avoiding unconditionally discarded prior evidence.
    destination.mkdir(parents=True, exist_ok=False)
    results = []
    for plan in plans:
        if args.only and plan['directoryId'] not in args.only:
            continue
        # This is a reviewed discovery URL, not a link taken from page content.
        source = plan['sourceUrl']
        result = safe_fetch(source, {urlsplit(source).hostname},
            school_identity_literal=plan['name'], dns_mode=args.dns_mode)
        result.update(directoryId=plan['directoryId'], name=plan['name'],
            discoveryFileSource=source,
            sourceReview='人工发现候选来源；获取许可不等于官方归属或入口审核通过')
        name = plan['directoryId'].replace(':', '_') + '.json'
        write_json(destination / name, result)
        results.append(result)
        print(plan['name'], result['network'], result.get('identityMatched'),
              len(result['links']), flush=True)
    write_json(destination / 'summary.json', {
        'finishedAt': utc_now(), 'dnsMode': args.dns_mode,
        'count': len(results), 'networkCounts': dict(Counter(r['network'] for r in results)),
        'productionApproval': False, 'results': results})


if __name__ == '__main__':
    main()
