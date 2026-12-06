# DATA-02 高校覆盖与失败清单

分类只描述调查结果，与生产 verified/unknown/revoked 枚举独立。时间为 UTC；未执行真实登录或课程导入。

| 学校 | 公共ID | 省份/层次 | 官方候选来源 | 已核验入口 | 结果 | 核验时间 | 访问条件/证据缺口 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 中国药科大学 | moe:4132010316 | 江苏省/本科 | https://jwc.cpu.edu.cn/4c/ca/c841a85194/page.htm | http://jsxsd.cpu.edu.cn/zgykdx/tyrz.jsp<br>http://jsxsd.cpu.edu.cn/zgykdx/<br>https://jwxt.cpu.edu.cn/jsxsd/sso.jsp | verified | 2026-10-12T06:27:20.309Z | 明文 HTTP；官方页面说明采用统一身份认证；仅核验公开来源，登录与导入未验证；明文 HTTP；无统一认证账号备用入口；仅核验公开来源，登录与导入未验证；官方课表查询/选课导航入口；与既有入口分别保留 |
| 西南交通大学 | moe:4151010613 | 四川省/本科 | https://jwc.swjtu.edu.cn/service/login.jsp | — | source_unreachable | 2026-10-12T06:27:20.309Z | 本轮安全请求失败；不归因于学校或推断入口已撤销。 |
| 温州职业技术大学 | moe:4133010864 | 浙江省/本科 | https://jwc.wzvtc.cn/ | — | ambiguous_target | 2026-10-12T06:27:20.309Z | 公开导航的教务登录链接仍指向导航栏目自身；未取得可区分用途的具体系统链接。 |
| 四川工程职业技术大学 | moe:4151012763 | 四川省/本科 | https://www.scpu.edu.cn/jwx/info/1093/4231.htm | — | source_unreachable | 2026-10-12T06:27:20.309Z | 本轮安全请求失败；不归因于学校或推断入口已撤销。 |
| 达州职业技术学院 | moe:4151012767 | 四川省/专科 | https://jwc.dzvtc.edu.cn/ | http://jwmis.dzvtc.edu.cn/web/web/web/index | verified | 2026-10-12T06:27:20.309Z | 明文 HTTP；高职专科教务入口 |
| 石家庄学院 | moe:4113010102 | 河北省/本科 | https://www.sjzc.edu.cn/jwc/index.html | — | insufficient_evidence | 2026-10-12T06:27:20.309Z | 导航链接为2022年系统说明页；本轮没有满足严格实际href审核的完整登录目标，不补猜协议。 |
| 北京大学 | moe:4111010001 | 北京市/本科 | https://dean.pku.edu.cn/ | http://elective.pku.edu.cn | verified | 2026-10-12T06:27:20.309Z | 明文 HTTP；本科选课入口 |
| 中国传媒大学 | moe:4111010033 | 北京市/本科 | https://jwc.cuc.edu.cn/fwms/list.htm | https://bkjw.cuc.edu.cn | verified | 2026-10-12T06:27:20.309Z | 本科教务系统；不与通用门户或独立选课入口混用 |
| 常州大学 | moe:4132010292 | 江苏省/本科 | https://jwc.cczu.edu.cn/main.psp | http://jwcas.cczu.edu.cn | verified | 2026-10-12T06:27:20.309Z | 明文 HTTP；校外登录方式请参阅官方说明，尚未实测 |
| 中国计量大学 | moe:4133010356 | 浙江省/本科 | https://jwc.cjlu.edu.cn/ | — | source_unreachable | 2026-10-12T06:27:20.309Z | 本轮安全请求失败；不归因于学校或推断入口已撤销。 |
| 山东大学 | moe:4137010422 | 山东省/本科 | https://www.bkjx.sdu.edu.cn/ | — | ambiguous_target | 2026-10-12T06:27:20.309Z | 智慧教学服务平台链接明确，但其是否为本人课表教务管理入口、适用范围尚未取得充分说明，不按主机wh推定校区。 |
| 中国石油大学（华东） | moe:4137010425 | 山东省/本科 | https://jwc.upc.edu.cn/ | https://jwxt.upc.edu.cn/sso.jsp | verified | 2026-10-12T06:27:20.309Z | 校方教务处发布的教务系统入口 |
| 哈尔滨工业大学 | moe:4123010213 | 黑龙江省/本科 | https://hituc.hit.edu.cn/bkjxpt/list.htm | — | outdated_reference | 2026-10-12T06:27:20.309Z | 本科教学平台位于老网站栏目且未给出现行系统链接；历史通知不能替代现行入口证据。 |
| 吉林大学 | moe:4122010183 | 吉林省/本科 | https://jwc.jlu.edu.cn/fwzn/xs1/xkzn.htm | https://cas.jlu.edu.cn/tpass/login?service=https%3A%2F%2Fiedu.jlu.edu.cn%2Fjwapp%2Fsys%2Femaphome%2Fportal%2Findex.do | verified | 2026-10-12T06:27:20.309Z | 官方教务系统统一身份认证入口；不改写 service 参数 |
| 大连理工大学 | moe:4121010141 | 辽宁省/本科 | https://teach.dlut.edu.cn/ | http://jxgl.dlut.edu.cn/student/ucas-sso/login | verified | 2026-10-12T06:27:20.309Z | 明文 HTTP；学生入口，不收录教师端 |
| 东北农业大学 | moe:4123010224 | 黑龙江省/本科 | https://www.neau.edu.cn/info/1039/13082.htm | — | insufficient_evidence | 2026-10-12T06:27:20.309Z | 2021年通知正文有学生网址，2023年通知提及SSO；尚缺当前准确发布href的审核证据，不把教师VPN条件扩大到学生。 |
| 武汉大学 | moe:4142010486 | 湖北省/本科 | https://news.whu.edu.cn/info/1007/67410.htm | — | outdated_reference | 2026-10-12T06:27:20.309Z | 2022年新闻网正文有本科教务网址，但缺当前来源导航实际href证据，不以旧正文直接收录。 |
| 武昌首义学院 | moe:4142012309 | 湖北省/本科 | https://jwc.wsyu.edu.cn/ | http://syjw.wsyu.edu.cn/xtgl/login_slogin.html | verified | 2026-10-12T06:27:20.309Z | 明文 HTTP；民办本科教务系统 |
| 南昌工学院 | moe:4136013421 | 江西省/本科 | https://www.ncpu.edu.cn/ | — | ambiguous_target | 2026-10-12T06:27:20.309Z | 来源返回重定向；未跟随新主机，须先单独核对新源归属。 |
| 江西财经大学 | moe:4136010421 | 江西省/本科 | https://jwc.jxufe.edu.cn/ | http://xk.jxufe.edu.cn/<br>https://jwxt.jxufe.edu.cn/jxcjcaslogin | verified | 2026-10-12T06:27:20.309Z | 明文 HTTP；选课平台，不自动替代本科教务系统；本科教务系统；单独选课平台另列 |
| 深圳职业技术大学 | moe:4144011113 | 广东省/本科 | https://www.szpu.edu.cn/xs.htm | http://xbkjwxt.szpu.edu.cn<br>https://jwxt.szpu.edu.cn/ | verified | 2026-10-12T06:27:20.309Z | 明文 HTTP；本科系统，须按本人层次选择；专科系统，须按本人层次选择；全校课表的校内限制不扩大到本入口 |
| 广州铁路职业技术学院 | moe:4144013943 | 广东省/专科 | https://www.gtxy.edu.cn/jwc/gzzd/content_14017 | — | source_unreachable | 2026-10-12T06:27:20.309Z | 本轮安全请求失败；不归因于学校或推断入口已撤销。 |
| 西安交通大学 | moe:4161010698 | 陕西省/本科 | https://jwc.xjtu.edu.cn/index.htm | https://jwxt.xjtu.edu.cn<br>http://xkfw.xjtu.edu.cn/ | verified | 2026-10-12T06:27:20.309Z | 本科教务系统；与选课系统分别列出；明文 HTTP；选课系统 |
| 兰州职业技术学院 | moe:4162012833 | 甘肃省/专科 | https://jwc.lvu.edu.cn/ | — | source_unreachable | 2026-10-12T06:27:20.309Z | 本轮安全请求失败；不归因于学校或推断入口已撤销。 |
| 重庆大学 | moe:4150010611 | 重庆市/本科 | https://jwc.cqu.edu.cn/info/1084/5966.htm | — | source_unreachable | 2026-10-12T06:27:20.309Z | 本轮安全请求失败；不归因于学校或推断入口已撤销。 |
