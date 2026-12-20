# WeiboPura x86 移植说明（开鸿 OS x86 · API23 · v0.5）

上游：`https://github.com/haohaoai0/WeiboPura`（GPLv3，是 `a307608689-afk/TiebaPura` 的 fork）。
本工程是其在 **Kaihong OS(x86) 6.1 / OpenHarmony API23 / ark13** 上的移植版。上游 README 见 `README.md`。

## 产物

| 版本 | 文件 | 说明 |
|---|---|---|
| v0.1 | `WeiboPura-x86_64-v0.1-signed.hap` | 首个可装包（API26 编译，含 API26 材质） |
| v0.2 | `WeiboPura-x86_64-v0.2-api23-signed.hap` | 剥离 API26 材质，真 API23 编译，min/target/compile 全 23 |
| v0.3 | `WeiboPura-x86_64-v0.3-alc-renew-signed.hap` | 加入 ALC/ALF 自动续期 |
| v0.4 | `WeiboPura-x86_64-v0.4-uifix-signed.hap` | 修复图片裁切/窗口全屏/关注消息/搜索框四个问题 |
| **v0.5** | **`WeiboPura-x86_64-v0.5-cookiefix-signed.hap`** | **消息/关注失败快速诊断：缩短超时、HTML 重定向识别、cookie 缺域明确提示（当前推荐）** |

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

## 验证状态

- ✅ 编译：`BUILD SUCCESSFUL`；签名：`Verify success`
- ✅ 反汇编自查：ark13、@hms 0、min/target/compile 全 23、无残留 API26 材质
- ✅ x86_64 模拟器（MatePad Pro 13 / API26）实测：冷启动、欢迎页、主界面、我的页、软件设置页均正常渲染，无闪退、无 WeiboPura 崩溃日志（截图见 `verify_screenshots/`）
- ✅ v0.4 模拟器复验（MatePad Pro 13 / 平板形态）：搜索页顶部搜索框已恢复（`09_v0.4搜索页含搜索框`）、消息页 `@我的/评论/赞` 三 Tab 真实骨架替代占位（`10_v0.4消息页三Tab`）、发现页热搜榜正常加载、无崩溃
- ✅ v0.4 PC 形态补验（MateBook Pro / 2in1，3120×2080）：安装后冷启动正常，系统标题栏（含最小化/最大化/关闭）完整绘制、底部 Dock 任务栏未被遮挡、应用内底部五 Tab（首页/发现/搜索/消息/我的）全部在窗口内可见——**`setWindowLayoutFullScreen(false)` 的 2in1 分支生效，第 2 项修复确认**（截图 `../_wp_api23_verify/MB01~MB05`）。关注 Tab 未登录时正确提示"请先在'我的'中粘贴你自己的微博登录 Cookie"，登录守卫正常。
- ⏳ 真机待验：文章卡片渲染实际效果（需登录态下带 page_info 的微博）、关注移动端回退真实数据、消息三类通知真实数据、微博登录、cookie 是否含 ALF/ALC、续期全链路、分享剪贴板兜底交互（这些依赖真实登录态/真实网络）
- 📌 验证设备约定（2026-12-20 用户确认）：已删除 MatePad Pro 13 模拟器，今后统一用 **MateBook Pro（PC/2in1）模拟器**验证。启动命令：`Emulator.exe -start "MateBook Pro" -noWindow -hdcPort 10001 -bootMode coldboot`；hdc 用 `-t 127.0.0.1:10001`；安装 HAP 须在工程目录下用相对路径（绝对路径会被 hdc 拼到 cwd 后面）；截图须 `export MSYS_NO_PATHCONV=1` 否则 `/data/local/tmp` 被 Git Bash 改写。

## 许可证与开源义务（GPLv3）

本工程衍生自 GPLv3 上游，遵守其条款：
- **仅个人使用/内部使用**：无需公开源码。
- **一旦分发**（发 HAP 给别人、上应用市场、打包进产品）：必须以 GPLv3 开源**整个改动后的工程源码**（含构建脚本），保留原版权声明与 LICENSE，标注改动，且不得用更严格的许可证再授权。
- 上游版权归 `a307608689-afk` / `haohaoai0` 所有；本移植改动同样受 GPLv3 约束。
