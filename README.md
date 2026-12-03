# skill_dangling_line_via

DDO251：Allegro 懸空線段／多餘過孔清理 SKILL（啟動指令 `ddo251`）。

## 檔案

| 路徑 | 說明 |
|---|---|
| `Allegro_DDO251_v0.33_NET_FormClose.zip` | v0.33 原版（17.4 / X24 / X25 已驗證） |
| `Allegro_DDO251_v0.33_X25R_patch.zip` | v0.33 + X25.1 報表 `(R)` 修正（待實機驗證） |
| `src/` | 修正版原始檔（解壓後內容） |
| `docs/DDO251_team_intro.pptx` | 組內功能介紹與安裝教學 |
| `docs/DDO251_manager_brief.pptx` | 主管導入效益說明（時間數字為估算） |
| `docs/DDO251_v033_mockup.png` | 依 `ddo251.form` 繪製的視窗示意圖 |

## 2026-12-03：X25.1 `(R)` 修正

Allegro X25.1 的「Dangling Lines, Via and Antenna Report」在 Net 欄位附加 ` (R)`（例如 `GND (R)`），
原版以完整字串比對圖面 NET，導致 25.1 所有懸空過孔顯示「未匹配」；24.1 正常。

修正只改 `ddo251.il` 的 `hd2533ReportNetMatches`：報表 Net 結尾恰為 ` (R)` 時先移除再比對，
其餘名稱仍須完全一致；座標、層別、Padstack 比對與所有保護規則不變。
`.form`／`ddo251_zh.txt` 與原版相同（CP950，請勿轉 UTF-8）。

待驗證：
1. 25.1 同一片板，懸空過孔不再「未匹配」，可定位與刪除。
2. 24.1 行為與原版相同。

## 安裝

四個檔案（`ddo251.il`、`ddo251.form`、`ddo251_pause.form`、`ddo251_zh.txt`）放同一資料夾，
修改 `ddo251.il` 尾端 `hd2533Directory`，再 `skill load("…/ddo251.il")`，輸入 `ddo251`。
詳見 `src/INSTALL_zh-TW.txt`。
