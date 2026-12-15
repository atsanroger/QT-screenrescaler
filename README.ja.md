# QT-screenrescaler

[繁體中文](README.md) | [English](README.en.md) | **日本語**

縦置きモニターだと、妙に使いにくい GUI ってありませんか？ 画面が切れるうえにスクロールもできないし、
全体を見ようと縮小しようとしても、それすらできないことがあります。

ムカつく！！！

Claude に、なぜこういう GUI はブラウザみたいに気楽に使えないのか聞いてみたら、
普通のウェブページではなく Qt で作られているからだそうです。

ムカつく！！！
というわけで、Claude に作ってもらいました。

Qt 6 アプリ（Nsight Compute、ParaView など）が**縦置き / 幅の狭いモニター**で切れないようにしつつ、
メインモニターは元のサイズのまま使える小さなツールです。

![縦置きモニターでの Nsight Compute の比較](docs/ncu-before-after.png)

同じレポート、同じ縦置きモニター（1080×1920 @150%）で、左が通常の表示、右が QT-screenrescaler 経由で開いたものです。

## 仕組み

Qt 6 は `QT_SCREEN_SCALE_FACTORS` に対応しており、**モニターごとに個別の倍率**を指定できます。
この倍率は Windows の DPI 倍率に掛け合わされるのではなく、**置き換え**られます。
ウィンドウをどのモニターにドラッグしても、Qt が自動的にそのモニターの倍率に切り替えます。

Windows 上の Qt 6 は、`\\.\DISPLAY6` ではなく**モニターの型番**（monitor friendly name、例：`DELL P2422H`）を
スクリーン名として使います。

QT-screenrescaler は起動時に次の処理を行います。

1. `QueryDisplayConfig` / `GetDpiForMonitor` で、各モニターの型番・物理解像度・Windows の拡大率を取得します。
2. `QT-screenrescaler.json` の `minLogicalWidth` から、各モニターの倍率を計算します：
   `factor = min(Windows の拡大率, 物理幅 / minLogicalWidth)`。0.05 刻みで、最小値は 0.5 です。
3. `QT_SCREEN_SCALE_FACTORS` と `QT_SCALE_FACTOR_ROUNDING_POLICY=PassThrough` を設定してから、アプリを起動します。

例（メイン 1920×1080 @125%、縦置き 1080×1920 @150%、`minLogicalWidth = 1080`）：

| モニター | Windows の拡大率 | QT-screenrescaler の倍率 | 論理幅 |
|---|---|---|---|
| メイン | 1.25 | 1.25（変更なし） | 1536 |
| 縦置き | 1.50 | 1.00 | 1080 |

## ファイル

| ファイル | 用途 |
|---|---|
| `QT-screenrescaler.ps1` | ランチャー |
| `QT-screenrescaler.json` | アプリごとに必要な最小論理幅 |
| `register-ncu.ps1` | `.ncu-rep` / `.ncu-proj` をダブルクリックしたとき、QT-screenrescaler 経由で開くようにする |

## 使い方

PowerShell 7（`pwsh`）が必要です。

```powershell
# 各モニターで使われる倍率を表示
pwsh -File QT-screenrescaler.ps1 -List ncu-ui

# 任意の Qt 6 アプリを起動
pwsh -File QT-screenrescaler.ps1 "C:\path\to\app.exe" [引数...]

# ncu-ui：最新版の Nsight Compute を自動で探す（アップグレード後も変更不要）
pwsh -File QT-screenrescaler.ps1 ncu-ui [レポート.ncu-rep]
```

### ショートカット

リンク先を次のように設定します。

```
pwsh.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "<QT-screenrescaler のパス>\QT-screenrescaler.ps1" ncu-ui
```

### .ncu-rep のダブルクリック

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File register-ncu.ps1             # 登録
pwsh -NoProfile -ExecutionPolicy Bypass -File register-ncu.ps1 -Uninstall  # 元に戻す
```

書き込むのは `HKCU\Software\Classes` だけなので、管理者権限は不要です。
Nsight Compute のアップグレード後にファイルのアイコンが空白になった場合は、もう一度登録を実行してください。

## 制限事項

- **Qt 6** でのみ動作します（Qt 5 のスクリーン名は `\\.\DISPLAYn` のため、未対応です）。
- 倍率はアプリの**起動時**にしか読み込まれません。Nsight Compute は単一インスタンスで動作するため、
  QT-screenrescaler 経由で開いていないウィンドウがすでにあると、レポートをダブルクリックしてもそのウィンドウの古い倍率のまま開きます。
- **同じ型番**のモニターが 2 台あると区別できません。
- スタートメニューなど、ほかの方法で起動したアプリは QT-screenrescaler を経由しません。
