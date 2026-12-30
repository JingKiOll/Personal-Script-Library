---
name: tampermonkey-dev-flow
description: 开发、修改、导入、调试油猴脚本（Tampermonkey userscript）时的低 token 标准流程。当用户要求写油猴脚本、改脚本、导入 .user.js 或排查脚本运行问题时使用。涵盖免快照自动重连、磁盘源码直同步油猴、按风险分级验证。
agent_created: true
---

# 油猴脚本开发流程（低 token 版）

## 核心原则

**最贵的不是浏览器操作，而是「源码全文进出对话」和「多一轮对话重算历史」。**
所以：工作区改稿用局部 `Edit`（不先 `Read` 全文），**同步源码走浏览器端 `fetch` 本地磁盘直连油猴**，源码绝不经过模型上下文。

| 环节 | 禁止做法（高 token） | 本 skill 标准做法 |
|---|---|---|
| 改工作区脚本 | `Read` 全文 → 全量 `Write` / 手抄全文 `patch` | 局部 `Edit` + `node --check`（不知精确文本时先 `Grep` 或小段 `Read`） |
| 连接油猴 | 开 popup → `take_snapshot` → `fill` → `list` 验证 | 拿码 → `navigate_page` 开 popup → 1 次 `evaluate_script` 内部消息连接（`ok:true` 即已连上） |
| 首次装新脚本 | `upload_file` 传路径；`ask.html` 里 `take_snapshot` | 本地 HTTP URL 导入；在 `ask.html` 用 `evaluate_script` 按文本点安装（**绝不截快照**） |
| 后续同步改动 | `tampermonkey_patch` 把整份源码手抄一遍 | 在 popup 页一次 `evaluate_script`：`fetch(本地URL)` 拿源码直接发给油猴 `patch` |
| 验证 | 多标签同时刷新、大快照、拉全量网络/日志 | 纯样式只 `node --check`；要验效果只 reload 1 个标签页、1 次短断言 |

> 通用纪律见 `long-task-no-rework`。工具通过 `ToolSearch` 加载时**优先用精确 `tool_names: [...]`**，少用宽泛关键词 `queries` 模糊搜（会顺带返回一堆无关大工具的完整 schema）。

## 第 0 步：前置就绪检查（只做必要的）

1. **只调一次 `mcp__tampermonkey__tampermonkey_list` 探活**：
   - 成功 → 调试 Chrome、扩展、油猴通道全部就绪，**直接开工**（不要先 `list_pages`、不要开 popup、不要检查扩展页能否打开）。
   - 返回 `Not connected to Tampermonkey Editors` → 执行第 1 步自愈。
   - 其他报错 / 工具不存在 → 用 `mcp__chrome-devtools__list_pages` 检查调试浏览器是否可拉起；若两个 MCP 缺失，告知用户在设置中启用，纯本地改稿仍可继续但无法同步进油猴。

> 关键认知：Tampermonkey MCP 服务端与浏览器解耦，能启动不代表扩展连上了；所有 CRUD 都经 WebSocket 由 **Tampermonkey Editors** 扩展（ID `lieodnapokbjkkdkhdljlllmgkmdokcm`）执行。纯改工作区文件不需要浏览器，但不会在油猴里生效。

## 第 1 步：连接自愈（4 次小调用，免快照免 fill）

6 位连接码在 MCP 进程或调试浏览器重启后会变，解码规则（源码确认）：`port = parseInt(code.slice(0,-2), 32) + 1024`，`authorization = code.slice(-2)`（最后两位字符）。

1. `mcp__tampermonkey__tampermonkey_get_connection_code` → 拿 6 位码。
2. `mcp__chrome-devtools__new_page`（`background: true`，`url: "chrome-extension://lieodnapokbjkkdkhdljlllmgkmdokcm/popup.html"`）→ 返回里直接拿新 `pageId`，**不用再调 `list_pages`**（若已有现成的非直播标签页也可直接 `navigate_page` 过去复用其 `pageId`）。
3. `mcp__chrome-devtools__evaluate_script`（带上面拿到的 `pageId`，`waitForStableDom: false`）：

   ```js
   () => new Promise(resolve => {
     const code = '在此填入6位码';
     const auth = code.slice(-2), port = parseInt(code.slice(0, -2), 32) + 1024;
     chrome.runtime.sendMessage(
       { method: 'connectWebSocket', args: { authorization: auth, port } },
       res => resolve(res || { ok: false })
     );
   })
   ```

   返回 `{ ok: true, ... }` 即 WebSocket 已连接并认证完成，**它本身就是连接验证，不要再调 `tampermonkey_list` 复验**。若返回 `ok:false` 或导航报 `--categoryExtensions` 相关错误，见 `references/environment.md`。
4. 关掉这个临时 popup 标签（`close_page`）或导航回原地址。连接由扩展 background 维持，关 popup 不影响连接。

> **坑**：`evaluate_script` 的 `args` 参数只接受快照里的元素 `uid`，**不能传普通字符串参数**；6 位码、文件名、URL 都要直接拼进 `function` 字符串里。连接码一次性内嵌即可，无需让用户手动填（让用户填要多一轮消息重算全部历史，反而更费 token）。

## 第 2 步：本地开发与同步进油猴

### 2.1 本地改稿（每次改动的第一步）

- 已存在脚本用 `Edit` 局部替换 + `node --check <文件>` 做语法检查；不要为改几处常量先 `Read` 全文。
- 首次新建脚本可 `Write` 一次。

### 2.2 本地静态服务（每个工作会话起一个即可）

首次 URL 导入和后面的「磁盘直同步」都需要一个带 CORS 的 `127.0.0.1` 静态服务（扩展页 `fetch(file://)` 会被拦截）：

- 脚本：`scripts/local_server.py`（与本 SKILL.md 同级的 `scripts/` 下）。
- 用 Bash 后台启动一次：`python "<skill目录>/scripts/local_server.py" --dir "<脚本所在目录绝对路径>" --port 8766`，`run_in_background: true`。
- 返回里看 `READY http://127.0.0.1:<端口>/` 拿到实际端口（端口占用会自动换端口，脚本本身不会崩）。文件名含中文/空格时 URL 用 `encodeURIComponent(文件名)` 拼。
- 整个任务结束清理时用 `TaskStop` 停掉该后台任务。

### 2.3 新建脚本：首次 URL 导入（油猴 `put` 已写死 405）

- 已实测 Tampermonkey 5.5.1 本体拒绝 `put` / `delete`（`405 Method Not Allowed`），`tampermonkey_put` / `tampermonkey_delete` 不可用。
- 导入步骤：
  1. `navigate_page`（或 `new_page`）打开 `chrome-extension://dhdgffkkebhmkfjojejmpbldmpobfkfo/options.html#nav=utils`。
  2. 在「从 URL 安装」输入 `http://127.0.0.1:<端口>/<encodeURIComponent后的文件名>` 并点安装（优先用一次 `evaluate_script` 找到对应输入框赋值并触发 click，避免多次 snapshot/fill；若用 `fill`+`click` 也可以，snapshot 只看一次）。
  3. 跳到 `ask.html` 安装确认页：**严禁 `take_snapshot`**（会把整份源码逐行倒进快照，单次上万 token）。直接 `evaluate_script`：
     ```js
     () => {
       const btn = [...document.querySelectorAll('input[type="submit"], button')]
         .find(b => (b.value || b.textContent || '').includes('安装') && !(b.value || b.textContent || '').includes('更新'));
       if (!btn) return { clicked: false, title: document.title };
       btn.click();
       return { clicked: true };
     }
     ```
  4. 装完**不必**专门再 `tampermonkey_list` 拿 UUID；下一步的同步片段会按 `@name` 自动查到 `path`。

### 2.4 后续修改：磁盘直同步（推荐，源码不进对话）

在 **Editors 的 popup 页面**（或后台新开一个 popup 页拿 `pageId`）执行一次 `evaluate_script`。它从本地服务读源码、按 `@name` 查已安装脚本路径、调油猴官方 `patch` 通道保存（元数据与缓存正常刷新）：

```js
async () => {
  const NAME = '在此填脚本 @name 名称';
  const URL = 'http://127.0.0.1:8766/' + encodeURIComponent('在此填文件名.user.js');
  const code = await (await fetch(URL)).text();
  const call = (action, extra) => new Promise((resolve, reject) => {
    const p = chrome.runtime.connect('dhdgffkkebhmkfjojejmpbldmpobfkfo');
    const t = setTimeout(() => { try { p.disconnect(); } catch (e) {} reject(new Error('timeout:' + action)); }, 8000);
    p.onMessage.addListener(m => { clearTimeout(t); p.disconnect(); resolve(m); });
    p.postMessage(Object.assign({ method: 'userscripts', action, messageId: 'm' + Date.now() }, extra || {}));
  });
  const lst = await call('list');
  const item = (lst.list || []).find(x => x.name === NAME);
  if (!item) return { ok: false, error: '油猴里未找到脚本: ' + NAME };
  const r = await call('patch', { path: item.path, value: code });
  return { ok: !(r.error || (r.response && r.response.error)), path: item.path, bytes: code.length, err: r.error || null };
}
```

要点（均已实测）：
- 直接发扁平消息 `{method:'userscripts', action, messageId, path, value}`，**不能包进 `args` 里**（包进去会超时）。
- `list` 返回项形如 `{namespace, name, path, requires}`，**`item.path` 本身就是 `<uuid>/source`**（不要用 `item.uuid`，它不存在，拼出来会 404）。
- 只回传 `{ok, bytes, err}`，不要把源码返回给模型。
- 小于 5KB 的微型脚本偶尔改一次，也可直接用 `tampermonkey_patch`；但养成统一走磁盘直同步的习惯最省。

### 2.5 其他约定

- **删除脚本**：走仪表盘 `options.html#nav=dashboard` 对应行删除（用 `evaluate_script` 点删除按钮），不要调 `tampermonkey_delete`。
- **确认边界**：用户在消息里已明确指定改哪个脚本、改成什么样，视为已确认，直接执行。仅在删除脚本、覆盖用户日常脚本库、或方案存在多解且用户未表态时先询问。

## 第 3 步：运行与调试闭环（按风险分级）

- **纯样式 / 参数数值改动**：`node --check` + 磁盘直同步即可。确需当场确认时，只 reload **1 个**目标标签页，跑一次短断言（查 computed style / 文本，返回几十字节）。
- **逻辑改动**：只 reload 要验证的那 1 个标签页（`navigate_page` `type: "reload"`），把多项断言合并进**一次** `evaluate_script`。
  - **脚本以 frame 为单位注入，但刷新顶层标签页会连带重载其 `/blanc` 子 iframe**，iframe 内的油猴脚本也会重新注入。所以不需要「分别刷外层和 iframe」，只刷那一个标签页即可，不要同时刷新多个直播标签。
- **报错排查顺序**：
  1. 先查控制台：`list_console_messages({ types: ['error'], pageSize: 20 })`（实测脚本的未捕获异常和 `console.error/warn` 能在这里拿到，加上 `warn` 可查跳过原因）。不要默认拉全量日志或全量 `list_network_requests`。
  2. 需要网络细节时才 `list_network_requests`（限定 `resourceTypes` 和最小 `pageSize`，长 URL 站点多时极易爆 token），或直接在 `evaluate_script` 里用性能条目 `performance.getEntriesByType('resource').filter(e => e.name.includes('关键字')).length` 只取条数。
  3. 页面 console 实在抓不到的沙箱内部问题，才在脚本里加 `GM_setValue` 日志钩子，再 `tampermonkey_get <uuid>/storage` 读回（注意 `@grant none` 的脚本没有 `GM_setValue`，用它会直接报未定义，须同时声明 `@grant GM_setValue`）。
- 测试完若只是临时点了「开始」做验证，记得在断言末尾点回「停止」，别给用户留着后台跑。

## 按需例外：使用用户日常 Chrome / 既有脚本库

**仅当用户明确说「用我的浏览器 / 用我的脚本库 / 日常 Chrome」时才执行本节**，平时默认操作调试 Chrome 的库，不预设任何脚本名单或数量。

- **切到日常 Chrome**：`tampermonkey_get_connection_code` 拿码后，这一步 Chrome 调试 MCP 够不到日常 Chrome，需请用户在**日常 Chrome** 的 Tampermonkey Editors 弹窗里填码，然后用一次 `tampermonkey_list` 确认连通。
- **切回调试 Chrome**：按第 1 步自动重连调试 Chrome 即可（无需用户动手）。
- **从日常库迁脚本到调试库（不用 `tampermonkey_put`）**：切到日常库后 `tampermonkey_get <uuid>/source` 读源码 → 保存为工作区 `.user.js` → 走 2.2 / 2.3 的 URL 导入到调试库。
- **不要用离线解析 LevelDB 当常规手段**：脚本库在 `Local Extension Settings\dhdgffkkebhmkfjojejmpbldmpobfkfo\` 下是 Snappy 压缩的 LevelDB，直接读只能拿到碎片，运行时还有锁。
- **代价提醒**：连日常 Chrome 时 Chrome 调试 MCP 仍连调试浏览器，看不到日常 Chrome 的 console；该状态下断连只能用户手填。要「边改边看」建议迁到调试库开发。

## 权限与边界

- 工作区内文件可自由读写；工作区外任何写/删/改（含 `~/.workbuddy/mcp.json`、第三方包、扩展目录、全局 skill）必须先征得用户同意。
- 修改 `~/.workbuddy/mcp.json` 后 MCP 不会自动重载，需提示用户在自定义连接器入口信任并启用。
- CodeMirror 编辑器 UI 自动化不可靠，不要作为写入方式；手抄全文的 `tampermonkey_patch` 只留给 <5KB 小脚本。

## 参考

本机环境细节、扩展 ID、连接码原理、油猴内部消息格式与常见故障表见 `references/environment.md`。
