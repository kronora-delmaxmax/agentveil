# AgentVeil (0.1 alpha)

**A tiny free macOS menu-bar app that drops opaque shields over your sensitive windows while an AI screen agent is running.**

When OpenAI Skydive (or Freefall, OpenSky, SeedDive, any screen-capturing desktop agent) streams your whole desktop, your 1Password, bank, mail and Messages windows are in frame too. AgentVeil watches for agent apps and covers the windows of apps **you** mark sensitive with solid, click-through shields — plus a one-hotkey full-screen privacy curtain.

> Free, MIT, local only. No network, no telemetry, no account.

## Download
- **Release zip:** https://github.com/kronora-delmaxmax/agentveil/releases/latest
- Unzip, move `AgentVeil.app` to Applications, **right-click → Open** the first time (the alpha is ad-hoc signed, not notarized).
- macOS 14+ · Apple Silicon.

## What it does (v0.1 alpha)
- 🛡 **Auto shield while an AI agent runs** — watches running apps for `Freefall`, `Skydive`, `ChatGPT`, `OpenSky`, `SeedDive`, `Claude`, `computer use` (list editable in config)
- 🪟 **Window shields** — finds on-screen windows belonging to your sensitive apps (default: 1Password, Bitwarden, Keychain Access, Passwords, Wallet, Alipay, Bank, Messages, Mail, Photos, Notes) and places a solid opaque click-through window exactly over each one; follows moves/resizes; removes when the agent stops
- 🚨 **Privacy curtain** — press `⌘⇧P` (or menu bar) for a full-screen opaque curtain over every display; press again to release
- ⚙️ **Config file** — `~/.agentveil/config.json` (`autoHide`, `sensitiveKeywords`, `agentKeywords`, `ignoreApps`)
- 🔒 **Permissions** — none. No screen-recording permission, no accessibility permission (it uses only public macOS APIs: `NSWorkspace`, `CGWindowListCopyWindowInfo`, borderless overlay windows, Carbon hotkey)
- 100% local, no network calls, no data stored.

## Honest limits (read before trusting it)
- This is **v0.1 alpha** — a tripwire, not a sandbox.
- It shields **whole windows** of listed apps by matching app name / bundle id. It does **not** shield individual browser tabs (e.g. a bank tab in Chrome) and does not read window titles.
- It covers **pixels** (so any screen capture records the solid shield). An agent using the **Accessibility API** to read UI text, or the clipboard, is not blocked by pixel shielding.
- HDMI capture cards / a camera pointed at the screen are not blocked.
- Some full-screen/exclusive macOS spaces may layer above normal overlay windows.
- If a shield target is missed, use the `⌘⇧P` curtain (covers everything).

## Build from source
Requires Xcode command line tools:

```bash
./build.sh          # produces AgentVeil-0.1.0.zip
open build/AgentVeil.app
```

## Test mode
```bash
# force agent-detected state (for smoke testing)
AGENTVEIL_LOG=/tmp/agentveil.log ./build/AgentVeil.app/Contents/MacOS/AgentVeil --simulate-agent
# start with curtain on
./build/AgentVeil.app/Contents/MacOS/AgentVeil --curtain
```
Logs go to `/tmp/agentveil.log` (or `$AGENTVEIL_LOG`).

## License
MIT — see [LICENSE](./LICENSE).
