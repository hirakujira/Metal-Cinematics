# Alpenglow

40 秒的駕駛座視角長鏡頭，60 fps，共 2,400 格。車從湖岸松林穿過一片金黃的白楊，最後駛上能看見雪峰的稜線。低角度的夕陽一直在左側，在樹幹間忽明忽暗。車速約 37 到 50 km/h。

## 影片與聲音

| 檔案 | 畫面或音訊 | 用途 |
| --- | --- | --- |
| `output/Alpenglow-4K60.mp4` | 3840 × 2160，HEVC Main 10，AAC 立體聲 | 16∶9 主版，保留天空與薄霧的 10 位元漸層 |
| `output/Alpenglow-4K60-AVC.mp4` | 3840 × 2160，H.264 High，AAC 立體聲 | 適合播放裝置不支援 10 位元 HEVC 時使用 |
| `output/Alpenglow-Scope-4K60.mp4` | 4096 × 1716，HEVC Main 10，AAC 立體聲 | 約 2.39∶1 的寬銀幕構圖 |
| `output/Alpenglow-4K60-ProRes.mov` | 3840 × 2160，ProRes 4444 | 後製用無聲版，完整色度取樣，無透明通道 |
| `output/Alpenglow-Ambience.wav` | 48 kHz、24 位元 PCM 立體聲 | 1,920,000 個取樣時間點，從第 0 格和 ProRes 對齊 |

所有影片使用 Rec.709 SDR、方形像素和固定 60 fps，畫面沒有內嵌黑邊、標題或剪接。每格由獨立的相機時間和快門區間渲染。兩種構圖都取自 4096 × 2304 的原始影格。16∶9 版以 Lanczos 濾波縮至 UHD，寬銀幕版則從上下各裁去 294 像素，保留水平方向的完整解析度。MP4 包含車內環境音，沒有配樂或人聲。

## 建置與重製

測試環境為 macOS 與 Apple M2 Ultra。需要支援 Metal 光線追蹤的 GPU、具 C++20 支援的 Apple Clang、macOS SDK、zsh，以及含 `libx264`、`libx265`、`prores_ks` 與 AAC 編碼器的 FFmpeg 和 ffprobe。程式在執行時編譯 Metal 著色器。請在專案根目錄執行，讓渲染器能讀取 `src/alpenglow/` 和 `assets/alpenglow/`。

先建置程式並試算第一格。較小的預覽會寫入 `work/preview.png`。

```sh
make alpenglow
make preview
```

完整重製依序執行以下步驟。原始影格約占 181 GB，另需預留編碼和輸出空間，建議至少留出 210 GB。全片重算需數小時，依 GPU 與編碼器速度而異。

```sh
make master
make sound
make deliver
make check
```

`make master` 會重用本次製作的逐格取樣數。

```sh
build/alpenglow work/uhd/f 4096 2304 720 0 2400 1 1536 1 @assets/alpenglow/samples.txt
```

位置參數依序為檔名前綴、寬、高、每像素取樣數上限、起始格、結束格（不含）、步長、間接光基準光線數、光圈倍率、取樣模式，以及選填的間接光快取檔名。寬度須為 16 的倍數。正式版的光圈倍率是 1，設為 0 可檢查車艙模型接縫。取樣模式有三種用法。

- 省略時，每格使用固定的取樣數。
- 傳入 `@assets/alpenglow/samples.txt` 時，依影格編號讀取每一行的取樣數，第一行是第 0 格。這是重製正式版的方式。不同 GPU、指令批次、編譯器或系統字體可能讓結果有細微差異。
- 傳入正數時，以秒數作為平均每格時間目標，每四格評估一次。這次第 0 至 1,277 格以每格 `5.43` 秒為目標，第 1,278 格起因應 GPU 同時處理其他工作改為 `4.76` 秒。實際取樣數記錄於 `work/uhd/f.sampling`，並匯出為隨附的 `assets/alpenglow/samples.txt`。調整只影響取樣密度，所有影格的曝光時間和播放速度都相同。

若需要反覆試算某幾格，可以在取樣模式後指定快取檔名。第一次會計算靜態間接光並存檔，再次執行會直接載入。程式檢查檔案長度、頂點數、索引數和光線數。改動場景、貼圖、著色器或光源後，請換用新檔名，以免套用舊光照。未指定檔名時，程式每次均重新計算。

```sh
build/alpenglow work/study/f 4096 2304 720 0 2400 300 1536 1 @assets/alpenglow/samples.txt work/study/light.bin
```

若只想重算第 1,440 格（第 24 秒），可用以下指令。

```sh
build/alpenglow work/detail/f 4096 2304 720 1440 1441 1 1536 1 @assets/alpenglow/samples.txt
ffmpeg -f rawvideo -pixel_format rgba64le -video_size 4096x2304 -i work/detail/f.1440.rgba -frames:v 1 -pix_fmt rgb48be work/detail.png
```

每格先寫到 `.part` 再更名為 `.rgba`，格式為已調色的 RGBA64LE，每像素 8 位元組。相同檔名前綴下，大小正確的既有影格會被略過，方便中斷後續算。這項檢查只看尺寸。修改程式、素材或取樣設定時，請改用新的工作目錄，以免沿用舊畫面。

可分別用 `scripts/alpenglow/encode.zsh 4k`、`scripts/alpenglow/encode.zsh scope`、`scripts/alpenglow/encode.zsh avc` 與 `scripts/alpenglow/encode.zsh edit` 編碼。第二個參數指定影格資料夾，或用 `-` 依序從標準輸入讀取原始影格。第三個參數指定整秒長度，預設為 40。短於全長的試片會寫入 `work/`，MP4 的聲音在最後一秒淡出。

## 成像方式

- `src/alpenglow/main.mm` 使用 C++20 與 Objective-C++ 呼叫 Metal，建立加速結構、管理各個相機視角、累積浮點影像並寫出影格。FFmpeg 負責影片編碼、聲音封裝與檢查。
- `src/alpenglow/scene.hpp` 以公尺為單位定義彎道、地形、車速、車身姿態與駕駛頭部運動。鏡頭對焦於 22 公尺，入瞳呈橢圓形。210 度快門在 60 fps 下曝光約 9.72 毫秒。每個子樣本重新計算視點、時間和光圈偏移。
- `src/alpenglow/landscape.cpp`、`src/alpenglow/cabin.cpp`、`src/alpenglow/dials.hpp` 和 `src/alpenglow/wind.cpp` 建立道路、湖岸、林木、岩塊、草叢、車艙、儀表和動態物件，合計約 1,049 萬個三角形和 1,881 棵樹。鳥翼、落葉與方向盤的姿態在快門期間更新。
- `src/alpenglow/bounce.metal` 以 GPU 光線追蹤計算靜態場景的天空遮蔽和一次間接漫反射。主要表面以每頂點 1,536 條光線為基準，葉片與遠處物件依距離和材質減少取樣。主視角使用光柵化、微表面反射與體積光。
- `src/alpenglow/light.metal` 處理天空與遠山、樹冠透光、湖面波紋、柏油骨材、路面水膜、擋風玻璃和鏡頭光學。車艙倒影、後視鏡、路面和湖中島嶼由額外視點繪製。正式版每格近處反射取 30 個時間點，遠處湖面取 5 個時間點。橫向光帶用調色前的高亮像素卷積，光斑依可見日面與光心調整。
- `src/alpenglow/sound.cpp` 依車速、路面接縫、軸距和引擎轉速合成聲音，使用不同頻帶與延遲模擬關窗後的車艙共鳴。

本片採混合式渲染，包含平面倒影、預先計算的間接光與鏡頭近似模型。天空、遠山與山頂細節來自具有視差的環境貼圖。樹枝和草叢用帶透明度的紋理覆蓋局部網格，林木、道路、車艙與相機運動由程式建立。12 張 PNG 素材均由內建 ImageGen 生成，提示詞和參考關係見 [素材提示詞](alpenglow/PROMPTS.md)。渲染時從 `assets/alpenglow/` 讀取貼圖。

## 驗證

`scripts/alpenglow/check.zsh` 會核對尺寸、色彩標記、格率、長度、格數及聲音取樣數。每格的顯示時間戳都必須落在 1/60 秒的格點上，且只出現一次。程式將影片完整解碼，再把每格縮小成灰階，交由 `src/common/check.cpp` 檢查亮度、相鄰格變化、空白與重複。JSON、CSV 與響度紀錄寫入 `work/validation/`，供進一步目視與聆聽檢查。
