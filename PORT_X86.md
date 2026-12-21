# WeiboPura x86 移植说明（开鸿 OS x86 · API23 · v0.17）

上游：`https://github.com/haohaoai0/WeiboPura`（GPLv3，是 `a307608689-afk/TiebaPura` 的 fork）。
本工程是其在 **Kaihong OS(x86) 6.1 / OpenHarmony API23 / ark13** 上的移植版。上游 README 见 `README.md`。

## 产物

| 版本 | 文件 | 说明 |
|---|---|---|
| v0.1 | `WeiboPura-x86_64-v0.1-signed.hap` | 首个可装包（API26 编译，含 API26 材质） |
| v0.2 | `WeiboPura-x86_64-v0.2-api23-signed.hap` | 剥离 API26 材质，真 API23 编译，min/target/compile 全 23 |
| v0.3 | `WeiboPura-x86_64-v0.3-alc-renew-signed.hap` | 加入 ALC/ALF 自动续期 |
| v0.4 | `WeiboPura-x86_64-v0.4-uifix-signed.hap` | 修复图片裁切/窗口全屏/关注消息/搜索框四个问题 |
| v0.5 | `WeiboPura-x86_64-v0.5-cookiefix-signed.hap` | 消息/关注失败快速诊断：缩短超时、HTML 重定向识别、cookie 缺域明确提示 |
| v0.11 | `WeiboPura-x86_64-v0.11-originalflow-signed.hap` | 回退原作移动 UA + 单一干净 cookie，关注/消息恢复真实数据 |
| v0.12 | `WeiboPura-x86_64-v0.12-ui-signed.hap` | 发现页两列热搜+跳转搜索、搜索返回/清空、消息页动态/消息双栏 |
| v0.13 | `WeiboPura-x86_64-v0.13-notices-signed.hap` | 会话列表（msglist）、动态页顶部渐隐修复 |
| v0.14 | `WeiboPura-x86_64-v0.14-chat-signed.hap` | 聊天详情框架与单聊/群聊接口 |
| v0.15 | `WeiboPura-x86_64-v0.15-uifix-signed.hap` | 首页推荐/关注居中下移放大 |
| v0.16 | `WeiboPura-x86_64-v0.16-chatfix-signed.hap` | 群聊识别（scheme 的 gid/uid）、首次登录引导 |
| **v0.17** | **`WeiboPura-x86_64-v0.17-chatui-signed.hap`** | **聊天页布局修正（顶栏/输入框）+ 字号优化（当前推荐）** |

包内自查（v0.4）：
- `versionName: 1.0.3`、`versionCode: 1000003`
- `minAPIVersion: 23`、`targetAPIVersion: 23`、`compileSdkVersion: 6.1.0.32`（OpenHarmony）
- `bundleName: com.weibopura.app`
- **@hms 依赖 0 个**（反汇编确认）；无原生 so（登录走内嵌 WebView）
- 续期代码入包确认：`WeiboAlcRenewManager` / `AlcRenewWeb` / `configCookieSync` / `login.sina.com.cn` 均在 abc 中
- v0.4 新代码入包确认：`WeiboNotifications` / `ArticleCard` / `fetchNotifications` / `ajax/message/mentionsAt` 均在 abc 中

编译：`BUILD SUCCESSFUL`（9s）；签名：`Verify success`，18 条目，zip 完整。

## API23 材质剥离（v0.2 起）

v0.1 虽能编译，但工程沿用 TiebaPura 的 API26 沉浸光感材质（`uiMaterial` + 140 处 `.systemMaterial()`），API23 SDK 编译报 42 错。v0.2 起：
- 新增 `ets/compat/uiMaterial.ets` 空壳兼容层（保留 `ImmMaterial` 签名，调用点零改动）
- 删除全部 132 行独占一行的 `.systemMaterial(...)` 链式调用
- `compileSdkVersion/targetSdkVersion` 由 `26.0.0` 改为 `23`，`build-profile.json5` 同步
- 结果：API23 SDK 真正编译通过，界面（含软件设置页材质档位）渲染完好

## 移植改动（相对上游）

上游工程是为 HarmonyOS 7 / API26 写的，用 `@kit.*` 新式导入。开鸿 API23 的 OpenHarmony SDK 缺 3 个 kit，因此做了等价替换：

| 上游依赖 | 开鸿替换 | 涉及文件 |
|---|---|---|
| `@kit.RemoteCommunicationKit`（rcp.Session/Request/Response/Form） | 本地兼容层 `ets/compat/rcp.ets`，用 `@ohos.net.http` 实现同签名接口 | HttpClient / WeiboHttpClient / WeiboService（仅改 import 路径） |
| `@kit.ShareKit`（systemShare / harmonyShare） | 本地兼容层 `ets/compat/share.ets`；`ShareController.show()` 直接失败 → 走上游已有的剪贴板兜底 | ShareUtil + 4 个页面（仅改 import 路径） |
| `@kit.UIDesignKit`（HdsNavigation / HdsTabs / HdsNavDestination / hdsMaterial / hdsEffect / TabsModifier） | 标准 ArkUI `Navigation` / `Tabs` / `NavDestination` + `.title(builder)`；移除 HDS 专有材质/光效/滚动联动 | Index / WeiboFeed / WeiboPostDetail / WeiboSettings / WeiboUserProfile / AboutSoftware / CommonComponents |

其它配置改动：
- `build-profile.json5` / `entry/build-profile.json5`：`runtimeOS HarmonyOS → OpenHarmony`，去签名配置（改命令行签名），`compatibleSdkVersion: 23`
- `hvigor/hvigor-config.json5`：去掉显式 6.26.2 依赖（改走 hvigorw.js 自带版本，避免 npm 404）
- `hvigorfile.ts`：去掉原作者本机签名注入逻辑
- `module.json5`：`deviceTypes phone → default`（OpenHarmony 不认 phone），去 `ohos.arkui.UIMaterial.state` metadata
- `apiAvailable('26.0.0')` → `sdkApiVersion >= 26`（开鸿编译器只接受 1~25 的 apiAvailable 参数）

## 编译方式（必须，避免终端弹窗风暴）

用 DevEco 自带 node 直接执行 hvigorw.js，强制 `--no-daemon`，且必须用 PowerShell：

```powershell
$env:JAVA_HOME = "D:\Program Files\Huawei\DevEco Studio\jbr"
$env:PATH = "$env:JAVA_HOME\bin;$env:PATH"
Push-Location "<本工程目录>"
& "D:\Program Files\Huawei\DevEco Studio\tools\node\node.exe" `
  "D:\Program Files\Huawei\DevEco Studio\tools\hvigor\bin\hvigorw.js" `
  assembleHap --mode module -p module=entry@default -p product=default -p buildMode=debug --analyze=false --no-daemon
Pop-Location
```

## ALC/ALF 自动续期（v0.3 新增，达成"1 年登录"）

微博网页登录下发短期 `SUB`（约 1 周）和长期 `ALC`/`ALF`（约 1 年）。上游只存 `m.weibo.cn` 一个域的 cookie + 无续期，故一周就掉登录。View 客户端（无源码、ark24 不可移植）靠隐藏 WebView 重放 SSO 链路换发新 `SUB`。v0.3 参照其**公开协议行为**用 ArkTS 独立实现（未复制 View 代码）：

**新增文件**
- `ets/service/WeiboAlcRenewManager.ets`：多域 cookie 收集/合并（`configCookieSync` 注入 5 个 web 域 + 2 个 mobile 域，`includeHttpOnly=true` 保留 HttpOnly 的 ALF/ALC）、时间戳持久化、续期判定、两段式 SSO URL 构造、结果回写。
- `ets/components/AlcRenewWeb.ets`：透明隐藏 ArkWeb 组件，监听 `AppStorage('alcRenewTrigger')`，两段式加载后收集 cookie 回写。

**关键参数**（从 View 字节码反汇编实测，非猜测）
- 15 个长期 cookie 键：`SUB/SUBP/ALF/ALC/SCF/SUS/SUHB/SSOLoginState/XSRF-TOKEN/WBPSESS/mweibo_short_token/_T_WM/MLOGIN/M_WEIBOCN_PARAMS/WEIBOCN_FROM`
- Web 域：`weibo.com / passport.weibo.com / login.sina.com.cn / passport.sina.com.cn / sina.com.cn`；Mobile 域：`m.weibo.cn / passport.weibo.cn`
- leg1（DESKTOP UA）：`login.sina.com.cn/sso/login.php?url=<weibo.com>&gateway=1&service=miniblog&entry=miniblog&useticket=1&returntype=META...`
- leg2（MOBILE UA）：`m.weibo.cn`
- 主动续期间隔 **12 天**、ALC 有效期 **30 天**、失败重试冷却 **1 天**

**改动文件**
- `WeiboLogin.ets`：登录时用标准桌面 UA（避免仿冒 UA 导致 `.weibo.com` 不下发 ALF/ALC），多域收集 cookie 一并保存，登录后触发一次续期。
- `Index.ets`：挂载隐藏 `AlcRenewWeb`，冷启动调用 `maybeRenew()` 判定。
- `WeiboService.ets`：响应被判为登录失效时后台触发续期，成功后靠 `weiboAuthTick` 让 UI 透明重试。

**已验证 / 未验证**：编译、签名、包内自查、x86_64 模拟器（API26）冷启动与主界面渲染不闪退已通过。但**续期网络全链路未实测**——模拟器无外网访问微博 API。需要真机且已登录（cookie 含 ALC/ALF）才能确认换发新 SUB 的实际效果；续期失败时会安全降级为原有"请重新登录"提示，不影响基本可用性。

## v0.4 真机反馈的四项修复

用户在开鸿真机对比手机官方微博后反馈四个问题，v0.4 逐项修复：

1. **文章图片裁切**：原版把文章卡片（page_title + content1 + page_pic 封面长图）当普通单图，塞进 `ThreadCard` 用 `height(220) + ImageFit.Cover` 裁切，文字被截断。修复：`WeiboPost`/`ThreadItemData` 增加 `article` 字段，`WeiboService.toPost` 解析 `page_info.page_title/content1/page_pic`；`ThreadCard`/`WeiboFeed`/`WeiboPostDetail` 新增 `ArticleCard` builder，封面用 `ImageFit.Contain`（不裁切）+ 标题/摘要/来源，且文章存在时抑制普通图片网格避免封面重复。
2. **PC 窗口默认全屏、顶栏收起/底栏被任务栏遮挡**：根因是 `EntryAbility` 里 `setWindowLayoutFullScreen(true)`。修复：`deviceInfo.deviceType` 为 `2in1`/`pc` 时改为 `setWindowLayoutFullScreen(false)`，交还系统标题栏与任务栏；手机/平板仍走沉浸式。
3. **关注/消息登录后不可用**：关注原用 `weibo.com/ajax/feed/friendstimeline`，粘贴的 m.weibo.cn Cookie 缺 weibo.com 域 XSRF/SUB 时会失败。修复：失败时回退移动端 `m.weibo.cn/api/container/getIndex?containerid=231093`。消息原本是占位文案"该功能暂未接入微博数据"，修复：新增 `WeiboNotifications` 组件 + `WeiboService.fetchNotifications`，实现 `@我的/评论/赞` 三类真实通知（接口 `weibo.com/ajax/message/mentionsAt|mentionsCmt|attitudes`，均为原版 HAP 字节码确认存在的接口），点击条目直达详情。
4. **搜索页无搜索框**：上游用 HDS `titleBar.bottomBuilder` 挂搜索框，移植时改标准 Navigation 丢失了。修复：`WeiboSearchBottomBuilder` 内嵌到搜索 Tab 内容顶部，`searchContentTopInset` 相应从 `+112` 改为 `+8`。

## v0.5：消息/关注失败的诊断与快速反馈

真机登录态下消息三个 Tab 一直停在"加载中"、关注提示接口不可用。v0.5 不改变接口本身，只让失败**快速且可诊断**：

1. **缩短超时**：`WeiboHttpClient` 的 `timeout` 从 connect 15s + transfer 30s 改为 8s + 12s；`compat/rcp.ets` 的 `readTimeout` 原来错误地把 connect+transfer 相加（≈45s），改为只用 transfer 预算。避免 UI 无限转圈。
2. **HTML 重定向识别**：`fetchNotifications` 在 JSON.parse 前检测响应是否以 `<` 开头或含 `visitor.passport.weibo.cn`/`passport.weibo.com`——无有效 cookie 时微博会把请求导向访客 SSO 页返回 HTML（实测 `m.weibo.cn/feed/friends`、`.../getIndex?containerid=231093` 均 302 到 visitor SSO）。这类响应现在明确报"登录态失效，请重新登录或更新 Cookie"，而不是笼统的解析失败。
3. **cookie 域诊断**：桌面 ajax 接口需要 `weibo.com` 域凭证（`XSRF-TOKEN`）。从 m.weibo.cn 粘贴的 cookie 缺这个时，消息/关注请求必然失败。v0.5 在请求前检查，缺了直接提示"请在'我的'里重新登录或粘贴完整 Cookie（含 XSRF-TOKEN）"，不再白发请求等超时。

### 为什么手机上能用、Kaihong 上失效

这是三层差异叠加，不是单个 bug：

- **鉴权体系不同**：微博官方 App 走 `api.weibo.com/2/...` + 内置 App Key + OAuth access_token（字节码里 `/2/like/to_me`、`/2/comments/mentions` 就是这类），不依赖浏览器 cookie。本移植是第三方 H5 客户端，走 `weibo.com/ajax/*` 和 `m.weibo.cn/api/*`，靠 cookie + XSRF-TOKEN。两者在微博服务端是两套风控策略——"官方 App 能用"推不出"第三方客户端也能用"。
- **运行时不同**：手机 HarmonyOS 是 ark24 + 完整 HMS；Kaihong x86 是 ark13 + OpenHarmony，缺 `RemoteCommunicationKit`，网络层换成自写 `@ohos.net.http` 兼容层。rcp 与 http 在 cookie 处理、重定向、header、TLS 指纹上的行为差异，会让严格的 `weibo.com/ajax` 校验不认。
- **网络出口**：PC/模拟器的出口 IP 与 UA 与手机不同，更易触发风控/验证码。

**结论**：这类客户端依赖微博未公开的 H5/桌面接口，对运行环境极度敏感，非原生环境里本就脆弱。真正的稳定性只有官方 App（OAuth）才有。v0.5 不承诺让接口变稳定，只保证"为什么不可用"一眼可见。

> 关于"逆向 View"：View 是 ark24 + 无源码 + API26，与 Pilicore 同类死局（ark24→ark13 仅格式兼容、指令集不兼容，无汇编器可做降级）。其唯一价值 ALC 续期已在 v0.3 用 ArkTS 重写进来。不采用。

## v0.11：关注/消息"接口不可用"的真正根因（对齐原作，已实测修好）

v0.7~v0.10 一直在错的方向上修：换接口路径、分域存 cookie、加退出登录按钮，均未解决。用户一句"手机识别登录就自动完成，移植版要手动点"点破了根因——**是我自己引入的两处偏离**：

1. **登录 UA 被我改成桌面 UA**：原作（`_weibopura_src/pages/WeiboLogin.ets`）用移动 UA `...(Linux; HarmonyOS)...WeiboPura/1.0` 登录，微博成功后跨域到 `m.weibo.cn`，`onPageEnd` 自动检测到 SUB → 自动完成登录。我改成桌面 UA 后会话停在 `weibo.com`，`m.weibo.cn` 域无 SUB → 自动检测失效 → 必须手动点"完成登录"。
2. **cookie 被多域合并污染**：`collectFromWebview()`/`collectDesktopCookie()` 把 weibo.com、passport.weibo.com、login.sina.com.cn、passport.sina.com.cn、sina.com.cn 五个域的 cookie 按名字合并，后写的 passport/sina 临时 SUB 覆盖真实登录 SUB → 桌面接口全部 `ok=-100`。

**修复（回到原作验证过的配置）**：
- 登录 UA 改回移动 UA，恢复自动登录链路（用户观察的"自动完成"）。
- `captureLoginCookie()` 只存单一 `m.weibo.cn` cookie，不再合并多域；清空遗留的分离 desktop cookie。
- `getDesktopCookie()` 改为返回主 cookie（原作证明一个 m.weibo.cn cookie 就能调 `weibo.com/ajax/*`）。
- 关注接口从 View 清单的 `unreadfriendstimeline + list_id` 改回原作的 `friendstimeline?count=20&max_id=`（无 list_id）。
- 消息接口、点赞桌面调用改用主 cookie。
- `tryRenewOnAuthFailure()` 改为 no-op、登录后不再立即 `trigger()`：切断"失败→续期→bump tick→重载→再失败"的刷新死循环；续期只由 Index 的 `maybeRenew()`（12 天周期）负责。`finish()` 续期只写单一 m.weibo.cn cookie，不再合并污染。

**实测（MateBook Pro 模拟器，v0.11，用现有登录态，无需重登）**：
- 关注页：数码闲聊站、定焦数码、人民日报等真实关注动态全部加载，无报错、无反复刷新 ✅
- 消息页：`@我的` 显示真实 @ 消息（随遇而安N99），无报错、无反复刷新 ✅
- 搜索框：可正常输入（截图显示键入的 "test"）——之前的"无法输入"是自动化坐标落点偏了，非代码 bug ✅

产物：`WeiboPura-x86_64-v0.11-originalflow-signed.hap`（编译 BUILD SUCCESSFUL、签名 Verify success、已装模拟器）

## 验证状态

- ✅ 编译：`BUILD SUCCESSFUL`；签名：`Verify success`
- ✅ 反汇编自查：ark13、@hms 0、min/target/compile 全 23、无残留 API26 材质
- ✅ x86_64 模拟器（MatePad Pro 13 / API26）实测：冷启动、欢迎页、主界面、我的页、软件设置页均正常渲染，无闪退、无 WeiboPura 崩溃日志（截图见 `verify_screenshots/`）
- ✅ v0.4 模拟器复验（MatePad Pro 13 / 平板形态）：搜索页顶部搜索框已恢复（`09_v0.4搜索页含搜索框`）、消息页 `@我的/评论/赞` 三 Tab 真实骨架替代占位（`10_v0.4消息页三Tab`）、发现页热搜榜正常加载、无崩溃
- ✅ v0.4 PC 形态补验（MateBook Pro / 2in1，3120×2080）：安装后冷启动正常，系统标题栏（含最小化/最大化/关闭）完整绘制、底部 Dock 任务栏未被遮挡、应用内底部五 Tab（首页/发现/搜索/消息/我的）全部在窗口内可见——**`setWindowLayoutFullScreen(false)` 的 2in1 分支生效，第 2 项修复确认**（截图 `../_wp_api23_verify/MB01~MB05`）。关注 Tab 未登录时正确提示"请先在'我的'中粘贴你自己的微博登录 Cookie"，登录守卫正常。
- ✅ v0.11 模拟器复验（MateBook Pro，登录态下）：关注页真实关注动态加载、消息页真实 @ 消息加载、均不再反复刷新；搜索框可输入（截图 `verify_screenshots/v11_follow.jpeg`、`v11_msg2.jpeg`、`v11_searchtype.jpeg`）
- ⏳ 真机待验：文章卡片渲染实际效果（需登录态下带 page_info 的微博）、评论/赞两类通知真实数据、微博登录自动完成链路（v0.11 已改回移动 UA，需退出登录后用新登录验证）、cookie 是否含 ALF/ALC、续期全链路（12 天周期）、分享剪贴板兜底交互
- 📌 验证设备约定（2026-12-20 用户确认）：已删除 MatePad Pro 13 模拟器，今后统一用 **MateBook Pro（PC/2in1）模拟器**验证。启动命令：`Emulator.exe -start "MateBook Pro" -noWindow -hdcPort 10001 -bootMode coldboot`；hdc 用 `-t 127.0.0.1:10001`；安装 HAP 须在工程目录下用相对路径（绝对路径会被 hdc 拼到 cwd 后面）；截图须 `export MSYS_NO_PATHCONV=1` 否则 `/data/local/tmp` 被 Git Bash 改写。

## 许可证与开源义务（GPLv3）

本工程衍生自 GPLv3 上游，遵守其条款：
- **仅个人使用/内部使用**：无需公开源码。
- **一旦分发**（发 HAP 给别人、上应用市场、打包进产品）：必须以 GPLv3 开源**整个改动后的工程源码**（含构建脚本），保留原版权声明与 LICENSE，标注改动，且不得用更严格的许可证再授权。
- 上游版权归 `a307608689-afk` / `haohaoai0` 所有；本移植改动同样受 GPLv3 约束。
