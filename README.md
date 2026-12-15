# QT-screenrescaler

**繁體中文** | [English](README.en.md) | [日本語](README.ja.md)

有沒有人偶爾覺得，一些GUI在直立式螢幕特別難用? 不是被切掉不給移動
甚至有時候想縮放看整體還不給看

氣氣氣

問一下CLAUDE為什麼這些GUI不能和brower一樣輕鬆自在
說因為它們是用QT寫的而不是一般瀏覽器

氣氣氣
所以我叫CLAUDE做了一個

讓 Qt 6 程式（Nsight Compute、ParaView…）在**直立 / 窄螢幕**上不再被切掉，
同時主螢幕維持原本的大小的小程式。

![Nsight Compute 在直立螢幕上的前後對照](docs/ncu-before-after.png)

同一份報告、同一台直立螢幕（1080×1920 @150%）：左邊是原本的樣子，右邊是用 QT-screenrescaler 開的。

## 原理

Qt 6 支援 `QT_SCREEN_SCALE_FACTORS`，可以**每台螢幕各自指定倍數**，
而且會**取代**（不是乘上）Windows 的 DPI 倍數。
視窗拖到哪台螢幕，Qt 就自動切換成那台的倍數。

Qt 6 在 Windows 上用**螢幕型號**（monitor friendly name，例如 `DELL P2422H`）
當螢幕名稱，不是 `\\.\DISPLAY6`。

QT-screenrescaler 啟動時會：

1. 用 `QueryDisplayConfig` / `GetDpiForMonitor` 取得每台螢幕的型號、實體解析度、Windows 縮放。
2. 依 `QT-screenrescaler.json` 的 `minLogicalWidth` 計算每台螢幕的倍數：
   `factor = min(Windows 縮放, 實體寬度 / minLogicalWidth)`，以 0.05 為單位，最低 0.5。
3. 設定 `QT_SCREEN_SCALE_FACTORS`、`QT_SCALE_FACTOR_ROUNDING_POLICY=PassThrough` 後啟動程式。

例（主螢幕 1920×1080 @125%、直立 1080×1920 @150%，`minLogicalWidth = 1080`）：

| 螢幕 | Windows 縮放 | QT-screenrescaler 倍數 | 邏輯寬度 |
|---|---|---|---|
| 主螢幕 | 1.25 | 1.25（不變） | 1536 |
| 直立 | 1.50 | 1.00 | 1080 |

## 檔案

| 檔案 | 用途 |
|---|---|
| `QT-screenrescaler.ps1` | 啟動器 |
| `QT-screenrescaler.json` | 每個程式需要的最小邏輯寬度 |
| `register-ncu.ps1` | 讓雙擊 `.ncu-rep` / `.ncu-proj` 經過 QT-screenrescaler 開啟 |

## 使用

需要 PowerShell 7（`pwsh`）。

```powershell
# 看每台螢幕會用多少倍數
pwsh -File QT-screenrescaler.ps1 -List ncu-ui

# 啟動任一 Qt 6 程式
pwsh -File QT-screenrescaler.ps1 "C:\path\to\app.exe" [參數...]

# ncu-ui：自動找最新安裝的 Nsight Compute（升級後不用改）
pwsh -File QT-screenrescaler.ps1 ncu-ui [報告.ncu-rep]
```

### 捷徑

目標設成：

```
pwsh.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "<QT-screenrescaler 路徑>\QT-screenrescaler.ps1" ncu-ui
```

### 雙擊 .ncu-rep

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File register-ncu.ps1             # 註冊
pwsh -NoProfile -ExecutionPolicy Bypass -File register-ncu.ps1 -Uninstall  # 還原
```

只寫入 `HKCU\Software\Classes`，不需要系統管理員權限。
升級 Nsight Compute 後若檔案圖示變空白，重新執行一次註冊即可。

## 限制

- 只對 **Qt 6** 有效（Qt 5 的螢幕名稱是 `\\.\DISPLAYn`，未支援）。
- 倍數只在程式**啟動時**讀取。Nsight Compute 只會開一個實例：
  已經有一個不是經過 QT-screenrescaler 開的視窗時，雙擊報告會沿用那個視窗的舊倍數。
- 兩台**同型號**螢幕會無法區分。
- 從開始選單或其他方式啟動的程式不會經過 QT-screenrescaler。
