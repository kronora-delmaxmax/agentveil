# AgentVeil 0.1 alpha — 发布文案

## Reddit（英文，humble / for-feedback tone）

**Title:** I made a free menu-bar app that drops solid shields over sensitive windows while AI desktop agents run — not sure if this is the right shape yet, tell me if it helps

**Body:**
```
Watching the Skydive / Freefall demos stream the whole Mac desktop to an agent got me thinking: cool, but my password manager, bank tab and mail were all just sitting there in frame. Freefall even has some self-protection, but nothing stops the agent from seeing other apps you happen to have open.

So I wrote a tiny free alpha: AgentVeil.
When an AI agent app is running (ChatGPT/Skydive, Freefall, OpenSky, SeedDive, Claude — editable list), it puts solid click-through shields over the windows of apps you mark sensitive (1Password, Keychain, Wallet, Alipay, bank, Mail, Messages, Notes…). There's also ⌘⇧P for a full-screen privacy curtain over every display.

• No network, no telemetry, no account; config is a local JSON file
• No screen-recording / accessibility permission needed
• macOS 14+ Apple Silicon, free, MIT

To be upfront about what 0.1 is: it's a tripwire, not a sandbox. It shields whole windows by app, not individual browser tabs, and it only blocks pixels — an agent reading UI text via Accessibility is a separate problem. I don't know yet if this is the right shape of the problem. If you run desktop AI agents, give it a spin and tell me what's missing or what breaks — I'll ship iterations based on feedback.

Download / source: https://github.com/kronora-delmaxmax/agentveil
```

## 小红书 / 知乎 / 微博（中文）

**标题（小红书 ≤20 字）：** `AI替你看屏幕，先给敏感窗口盖块盾`
**备选：** `做了个给AI代理挡屏的小工具`

**正文：**
```
最近看到 OpenAI Skydive 这类“桌面 AI 代理”：它直接把整块 Mac 屏幕当视频流看，帮你点鼠标。
厉害归厉害，但我一想到自己开着的 1Password、网银、邮件窗口也在它镜头里，就有点虚。

于是做了个免费小工具 AgentVeil：
· 检测到桌面 AI 代理（ChatGPT/Skydive、Freefall、OpenSky、SeedDive、Claude 等）在运行时
· 自动给你指定的敏感 App 窗口盖上一块不透明的“盾牌”（点击可穿透，不影响你操作）
· 代理退出后自动撤掉
· ⌘⇧P 一键全屏隐私帘
· 纯本地、不联网、不要账号、不开屏幕录制权限
· 敏感 App 名单在本地配置文件里，自己随便加

说明：这是 0.1 alpha，只做基础保护——遮的是整个 App 窗口（不遮浏览器某个标签页），只挡屏幕像素（不挡读屏文本）。不知道是不是大家真正想要的，先放出来看看能不能帮到大家，欢迎吐槽/提需求。

开源免费（MIT），源码和下载：GitHub 搜 AgentVeil（或评论区见链接）
```

## 给早期用户的 FAQ 回复模板
- “only shields whole app windows” → “Yes — v0.1 matches whole apps by name/bundle id; browser tab masking and window-title matching are on the list.”
- “What about Accessibility text?” → “Pixel shield doesn't block AX/clipboard reads. If there's demand I'd add a stronger mode (minimize/lock/quit the agent while protected).”
- “Tested with Skydive?” → “Built and verified against a simulated agent + a mock screen-capture check; I don't have a Skydive seat myself, so tester feedback from people running real agents is exactly what I need.”
