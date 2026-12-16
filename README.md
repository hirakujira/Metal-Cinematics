# Metal Cinematics

這個專案用 C++、Objective-C++ 和 Metal 在 Mac 上離線渲染兩部 40 秒的長鏡頭短片。Crystal Depths 穿過地下瀑布，沿湖心的水晶升向天光。Alpenglow 從駕駛座望出去，沿著夕陽下的林間公路駛向雪峰。

## Crystal Depths

在 Mac 上雙擊 [Render-Crystal.command](Render-Crystal.command)。腳本會自動編譯、合成配樂和環境音、渲染並封裝成片。終端機會顯示進度和預估剩餘時間。中斷後重新雙擊，就會接著算。

**成片**　`output/crystal/Crystal-Depths-4K60.mp4`，40 秒、3840 × 2160、60 fps、HEVC Main 10、AAC 立體聲。

請使用支援 Metal 光線追蹤與動態三角形的 Mac，備妥 Xcode Command Line Tools、含 10 位元 libx265 的 FFmpeg 和 ffprobe，並預留 170 GB 可用空間。運算期間保持接電，筆電請保持開蓋。

如需另外重建三視圖，在專案目錄執行 `make crystal-survey`。詳見[場景、三視圖與素材](docs/crystal.md)。

## Alpenglow

[Alpenglow 製作說明](docs/alpenglow.md)涵蓋場景設定、渲染方式和輸出格式。

## 專案結構

兩部影片各自管理原始碼、素材與建置規則，共用 `src/common/` 的數學函式。`assets/` 只存放渲染時讀取的檔案，分鏡圖與提示詞收在 `docs/`。建置程式、暫存影格和成品分別位於 `build/`、`work/`、`output/`，皆不納入版本控制。
