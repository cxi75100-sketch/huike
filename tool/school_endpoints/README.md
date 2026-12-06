# 静态入口来源核验与可复现构建

2026-10-22补充：现目录13校18入口，追加NCPU官方PDF第13页明文IP URL。`reviewed_supplements.json`冻结独立审核与观察时间，curate_reviews在保留原15条审核的同时合入新记录，可按旧冻结时间重放并得到当前reviewed完整字节。`officialDocumentUrl`来自web.open实际阅读；`evidence/ncpu-document-20261022.json`的`pageSha256`为历史接口字段，`hashScope=verifiedExcerptUtf8`明确只校验所保留短摘录，不是PDF字节摘要；没有PDF文件落盘。本地Python HTTPS失败不冒充成功，公开阅读器成功与本地网络失败分别记录。构建校验摘录中学校名/准确URL、页面索引、reader、hashScope及摘录SHA。静态URL摄入只为`http://218.204.129.252:8088/jwglxt`新增精确IP例外，仍禁止IP来源获取/任意其他IP目标。该例外不影响DNS/public-IP网络请求策略，也不改变WebView主机确认或HTTP风险。当前48项Python回归，来源核验不等于登录/导入成功；旧25校survey保留原调查历史，不回写为当日全量复核。

DATA-02：25校调查，12校17个正式入口（新增15，原CPU两条保持）。来源可信与登录/协议/导入成功分开；所有目标未被自动请求。`coverage.md` 为25校覆盖表，完整元数据和失败原因在 `survey_results.json`。

## 环境与边界

使用项目现有主机 Python 3.12、BeautifulSoup；不新增或升级 Flutter 依赖。不保存原始HTML、公开页中的人员名单/联系方式、账号、Cookie、Token或真实课表。只保留短服务标签、校方身份匹配结果、来源标题/日期、完整公开链接、时间、内容SHA及检查结果。

默认 system DNS 要求全部返回地址为公网，本机TUN返回198.18/2001:2保留段时严格拒绝。显式 `--dns-mode doh` 使用 Cloudflare 文档约定的JSON DNS接口，固定公共1.1.1.1、TLS SNI cloudflare-dns.com、准确question与有界CNAME链核验A/AAAA；不自动回退、不放行私网/fake-IP、不使用环境代理。原学校HTTPS连接固定到核验后的公共IP，证书/SNI/Host仍对应原学校主机。参考 https://developers.cloudflare.com/1.1.1.1/encryption/dns-over-https/make-api-requests/dns-json/ 。DNS可信不等于学校与入口可信。

系统DNS调用5秒有界；来源connect≤5秒/read≤10秒，整个HTTPS请求≤15秒含响应头，正文≤2MiB。DoH单次connect3/read5、整个请求8秒、正文≤64KiB。默认retry0、最多1，进程内请求间隔≥1秒。重定向不跟随、HTTP非200分类、TLS/DNS/超时分别记录，不能把URL格式合格当作网络访问安全。只有白名单中人工发现的公开源被请求；从源提取的登录目标永不请求。

## 工作流与原始文件

1. `survey_pool.json`：正式调查前选定25校，精确来自MOE3196目录；记录地区/层次/公民办、选择理由与一次调查前替换。
2. `discovery_a.json` / `discovery_b.json`：发现线索。即使标记 official_page_opened，也不直接等同生产verified。
3. `evidence/`：保留每次来源观测。`system-dns-blocked`保存25校首次拒绝；`doh-20261012`保存25校显式DoH检查；`followup-20261012`保存3条已发布导航的后续公开说明页。重复运行须使用新的output-dir，不覆盖之前失败。
4. `curation_choices.json`：逐条核对完整源后，明确选择的准确label+URL+适用层次；没有推测域名/路径。Codex执行证据判断、独立Agent复核，不声称有人类额外批准。
5. `reviewed_entries.json`：冻结人工式证据审核记录，含准确来源/目标/学校名/主机/摘要哈希/时间/证据路径。非网络抓取自动产物的信任升级；仅明确choices能转为审核记录。
6. `catalog_baseline.json`：原ENDPOINT-01两条记录冻结。构建保留其顺序和内容，新增按directoryId+endpointId排序；后续任务应保留完整reviewed集合，不清空历史记录来减少目录。
7. `audit_pipeline.py rebuild`：严格检查review、证据、外键/重复/URL/日期等，再生成生产JSON、diff和独立主机审核清单。schemaVersion保持1，FNV-1a32按键排序UTF-8 JSON确定性生成，不手改校验值。FNV和页面SHA仅完整性/追溯，不是认证。
8. `report_survey.py`：生成25校覆盖表与独立结果分类；verified/insufficient_evidence/source_unreachable/ambiguous_target/outdated_reference等不是生产状态枚举。

新增精确来源/服务主机需要与 `reviewed_host_pins.json` 一致地维护 Dart 原有常量；这只是目录来源审核数据，不扩展 WebView 的导航白名单。新增记录未经审核的host、猜测target、来源缺失均不能进入目录。

## 离线复现（无网络）

在仓库根目录执行，Windows输出中文可先设置 `PYTHONIOENCODING=utf-8`：

```text
python -m unittest discover -s tool/school_endpoints -p test_audit_pipeline.py -v
python tool/school_endpoints/curate_reviews.py --reviewed-at 2026-10-12T06:27:20.309Z --output build/school-endpoint-data-02/reviewed-replay.json
python tool/school_endpoints/audit_pipeline.py rebuild --check
python tool/school_endpoints/report_survey.py
flutter analyze --no-pub
flutter test --no-pub --concurrency 2 --reporter expanded
git diff --check
```

本轮显式冻结时间使curation可复现；新调查应使用真实新核验时间，不能重用旧时间假装重核。`--check`只读核对三个生成文件；需要更新时运行不带check的rebuild，由同一算法生成count/完整性/diff/pins。生产asset可完全离线加载。不能因为自声明approved和hash就接受不可信远程输入；本工具只处理本地经审核的数据。

## 有界网络重核（不请求目标）

```text
python tool/school_endpoints/check_official_source.py --dns-mode doh --output build/school-endpoint-data-02/cpu-next-observation.json
python tool/school_endpoints/survey_sources.py --dns-mode doh --output-dir tool/school_endpoints/evidence/new-audit-YYYYMMDD --only moe:4132010316
```

`survey_sources.py`不带only调查全部25所；来源主机许可只允许获取候选页，不证明来源身份。必须按新目录名保存失败历史，再核对目录ID、完整学校归属与本科/专科/教师/学生/研究生等适用范围。正文URL、脚本跳转、图片中的链接若未满足现有准确anchor证据规则，则保留候选，不将提取结果自动提升为可信。

## 验证边界

46项Python测试、4项新Flutter数据关联测试；最终全量500项。新目录12所并非12所导入支持，目标联网、SSO/VPN使用、登录、协议和真机导入均未验。CPU后续一次原checker复核在DNS阶段超时，未请求源页（evidence/recheck-20261012保留），不从网络失败推定学校网站故障或撤销。只有官方明确撤销/迁移证据才改状态，避免错误删除；维护建议30天源复核，365天生产推荐上限仍保持。

未来需要签名manifest/防回滚/审核与撤销流程，本轮不开发远程更新或新协议。
