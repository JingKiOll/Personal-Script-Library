# 本机环境参考（2026-12-30 复核）

## MCP 配置

配置文件：`C:\Users\Control Loop\.workbuddy\mcp.json`（工作区外，改前须征得用户同意）

- `tampermonkey`：stdio，`node D:\Tools\nodejs\node_global\node_modules\tampermonkey-mcp\bin\tampermonkey-mcp`
- `chrome-devtools`：stdio，`D:\Tools\nodejs\node.exe D:\Tools\nodejs\node_global\node_modules\chrome-devtools-mcp\out\Default\gen\src\bin\chrome-devtools-mcp.js`，参数：
  - `--ignore-default-chrome-arg=--disable-extensions`（允许调试浏览器加载扩展）
  - `--categoryExtensions`（允许导航 `chrome-extension:` 页面、列出扩展）

## 两个 Chrome 实例

| | 日常 Chrome | 调试 Chrome |
|---|---|---|
| 程序 | `C:\Program Files\Google\Chrome\Application\chrome.exe`（v159） | 同一程序，未另装 |
| user-data-dir | `C:\Users\Control Loop\AppData\Local\Google\Chrome\User Data` | `C:\Users\Control Loop\.cache\chrome-devtools-mcp\chrome-profile` |
| 扩展 | Tampermonkey + Editors + 其他，独立的脚本库（内容随用户变动） | Tampermonkey 5.5.1 + Tampermonkey Editors 1.0.7，独立的脚本库（内容随开发变动） |
| 脚本数据目录 | `AppData\Local\Google\Chrome\User Data\Default\Local Extension Settings\dhdgffkkebhmkfjojejmpbldmpobfkfo\`（Snappy 压缩 LevelDB，离线只能读碎片） | `~/.cache/chrome-devtools-mcp/chrome-profile\Default\Local Extension Settings\dhdgffkkebhmkfjojejmpbldmpobfkfo\` |
| 控制方式 | Editors 弹窗手工填码（Chrome MCP 够不到） | Chrome 调试 MCP 全自动 |

扩展 ID：
- Tampermonkey：`dhdgffkkebhmkfjojejmpbldmpobfkfo`
- Tampermonkey Editors（连 MCP 用）：`lieodnapokbjkkdkhdljlllmgkmdokcm`（弹窗页 `popup.html`）

调试 profile 为固定持久目录，正常重启不会清空插件或设置；仅当 `.cache` 被清理软件删除、或 MCP 配置改变 profile 时才丢失。装扩展必须走正常安装流程让 Chrome 写进 `Preferences` / `Secure Preferences`，手工复制文件夹会被启动清理。

## 连接码与 WebSocket 机制（源码确认）

`tampermonkey-mcp` 每次进程启动创建一个 `TampermonkeyWebSocketServer`（监听 `localhost` 随机空闲端口）：

- 连接码 = `base32(port - 1024) + 2位auth字符`（共 6 位，例如 `1i12g5`）。
- 解码：`port = parseInt(code.slice(0, -2), 32) + 1024`，`authorization = code.slice(-2)`。
- Editors 的 `background.js` 收到 `chrome.runtime.sendMessage({ method: 'connectWebSocket', args: { authorization, port } })` 后建立 WebSocket 并发送认证串，**握手+认证成功后才回调 `{ ok: true }`**。
- 连接由扩展 background 维持（带 KeepWebsocketAlive alarm 保活，服务端每 15 秒 ping）；关掉 popup 页不影响连接。WorkBuddy 重启 MCP 进程或调试 Chrome 重启 → 旧码失效 → 按 `SKILL.md` 第 1 步自动重连。

## 已验证的免快照自动重连（4 步）

1. `tampermonkey_get_connection_code` → 6 位码
2. `new_page({ url: 'chrome-extension://lieodnapokbjkkdkhdljlllmgkmdokcm/popup.html', background: true })` → 直接用返回里的 `pageId`（返回里还附带了 `sw-1`、`sw-2` 两个 service worker id，需要时可一并取用）
3. `evaluate_script({ pageId, waitForStableDom: false, function: <popup内发 connectWebSocket 的代码，码内嵌字符串> })` → 返回 `ok: true` 即为已连接，无需再 `list` 复验
4. `close_page({ pageId })`（或 `navigate_page` 回原地址）

注意：`evaluate_script` 的 `args` 只接受页面快照中的元素 uid，传字符串会失败；参数一律内嵌进 `function` 字符串。

## 油猴内部 `userscripts` 消息通道（已实测）

Tampermonkey 本体对**来自扩展自身的 port 连接**开放 `userscripts` 接口（Editors 的 MCP 桥就是走这条通道）。因此在 Editors 的 popup 页（或其 service worker）里可以直接：

```js
const p = chrome.runtime.connect('dhdgffkkebhmkfjojejmpbldmpobfkfo');
p.postMessage({ method: 'userscripts', action: 'list', messageId: 'm1' }); // 扁平字段，不套 args
```

- 支持 action：`list`、`get`、`patch`（`put`、`delete` 被 Tampermonkey 5.5.1 硬编码返回 `405 Method Not Allowed`）。
- 消息字段必须放顶层：`{ method: 'userscripts', action, messageId, path, value }`；放进 `args` 里会收不到响应而超时。
- `list` 回调消息形如 `{ messageId, list: [{ namespace, name, path, requires }] }`；其中 `path` 直接就是 `<uuid>/source`（项里没有 `uuid` 字段，拼 `item.uuid + '/source'` 会得到 404 Not found）。
- `patch` 的 `value` 为完整源码字符串（全量替换），走的就是油猴官方保存函数，会正常更新存储与元数据。
- 配合 `scripts/local_server.py`（带 `Access-Control-Allow-Origin: *` 的 `127.0.0.1` 静态服务），在 popup 页 `fetch('http://127.0.0.1:<port>/<url编码文件名>')` 拿到源码再 `patch`，可让 20KB 级源码完全不进入模型对话（一次同步只需一次 `evaluate_script`）。

## 常见故障

| 现象 | 原因 | 处理 |
|---|---|---|
| 工具清单里没有 `mcp__tampermonkey__*` 或 `mcp__chrome-devtools__*` | 对应 MCP 未在 WorkBuddy 启用（或 ToolSearch 未精确加载） | 先用 ToolSearch `tool_names` 精确加载；确实没有则请用户启用 |
| `tampermonkey_list` 报 `Not connected to Tampermonkey Editors` | MCP 重启或调试 Chrome 重启导致旧码失效 | 按第 1 步 4 步自动重连，无需用户手填 |
| `navigate_page` 报 `--categoryExtensions` 错误 | Chrome MCP 缺扩展类别开关 | 征得同意后在 `~/.workbuddy/mcp.json` 加 `--categoryExtensions` 并让用户启用新 MCP |
| 连接消息回调 `{ok:false}` 或超时 | 端口解析错 / MCP 进程重启生成了新码 | 重新 `tampermonkey_get_connection_code` 拿最新码重试一次 |
| `patch` 返回 `{"number":404,"message":"Not found"}` | 路径写错（如误用 `item.uuid`，或脚本已被删/改名） | 用 `action:'list'` 实时查到的 `item.path`（即 `<uuid>/source`） |
| `put` / `delete` 返回 `405 Method Not Allowed` | Tampermonkey 5.5.1 本体硬编码拒绝 | 新建走 `options.html#nav=utils` URL 导入；删除走 `options.html#nav=dashboard` 页面操作 |
| 磁盘直同步 `fetch` 报 CORS 或 `Failed to fetch` | 本地服务没启动，或没带 `Access-Control-Allow-Origin: *` | 用本 skill 的 `scripts/local_server.py` 启动服务（自带 CORS 头） |
| 改完脚本页面行为没变 | 页面未重新注入（或浏览器里启用的是旧版同名脚本 / 多个点赞脚本同时启用） | reload 目标标签页；在油猴仪表盘确认旧版已禁用、只有一份生效 |
| 活动页外层有 `/blanc` iframe 但没看到预期面板 | 面板归属 frame 不对，或脚本只在顶层建了面板 | 检查 `/blanc/...?liteVersion=true` iframe 内是否已建面板；刷新外层标签会连带重载 iframe |
| 页面 console 看不到脚本错误 | 少数跨域沙箱内部错误不冒泡到页面 | 先用 `list_console_messages({types:['error'],pageSize:20})`（一般能拿到）；仍无则加 `@grant GM_setValue` 写日志再 `tampermonkey_get <uuid>/storage` |
| 仪表盘 `ask.html` 快照后上下文暴涨 | 快照把整份源码逐行列出 | 永远不在 `ask.html` 用 `take_snapshot`，改用 `evaluate_script` 点「安装」按钮 |

## 网络提示

未开 VPN 时 `developer.chrome.com` 等外网文档站不可达；B 站等国内站点与 `127.0.0.1` 本地服务可正常访问。
