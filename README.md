# RH850/F1KM-S1 I2C 空殼 Boot — Boot64K

[繁體中文](README.md) | [English](README.en.md)

獨立 CS+ 工程 `Sample_Project_RH850_S1_I2C_Empty_Boot64K`，目標為 R7F701684、100-pin、1 MiB Code Flash。
配對 Boot 保留 64 KiB。外部晶體為 16 MHz，CPU 時脈為 120 MHz。

- RIIC1：SDA 為 P8_0 (SC route 42$1)，SCL 為 P8_1 (SC route 43$1)。
- 自訂命令、握手與封包解析保留空白。
- 映像有效性及更新狀態由產品實作定義。
- 不附帶映像格式、驗證演算法或更新引擎。
- 不依賴 ISP Tool、其 Host bridge 或 Metadata。

## 在 CS+ 首次使用

1. 在 CS+ for CC 開啟 `Sample_Project_RH850_S1_I2C_Empty_Boot64K.mtpj`。
2. 確認目標為 `R7F701684`，建置模式為 `DefaultBuild`。
3. 選擇 Rebuild Project，檢查完整輸出及 pre/post-build 檢查結果。
4. 另外開啟並重建[配對工程](https://github.com/released/Sample_Project_RH850_S1_I2C_Empty_Boot64K_app/blob/main/README.md)。
5. Boot 使用 `*_program.mot` 燒錄，App 使用 `*_program.hex`。
6. 從 Reset 經 Boot 啟動。預設有效性回呼回傳 0，產品策略尚未實作時會留在 Boot。

[完整 CS+ 與 FCL 指南](docs/PROJECT_GUIDE.md) · [HTML](docs/PROJECT_GUIDE.html) · [PDF](docs/PROJECT_GUIDE.pdf)

## 程式入口

| 檔案 | 責任 |
| --- | --- |
| `custom_func.c` | `hardware_init()` 初始化及前景 `loop()` |
| `boot_layout.h` | 分區、時脈、I2C 位址與緩衝區大小 |
| `hal/protocol/user_protocol.c` | 空白的 `UserProtocol_Init/Process/Poll()` |
| `hal/image/user_image.c` | 空白的 `UserImage_ValidateApplication()` 與僅 Boot 使用的 `UserImage_UpdateActive()` |
| `hal/i2c/device_i2c.c` | RIIC1 ISR 傳輸、STOP 分隔請求及有界回覆 |
| `hal/flash/device_flash.c` | 僅 Boot 使用的 FCL 初始化、擦除及分頁寫入 |
| `hal/device/device_handoff.c` | Boot 跳轉 App 及重置返回 Boot |
| `.scfg`、`src/smc_gen` | 工程本地 Smart Configurator 設定及產物 |

## 分區與占用

| 項目 | 位址 / 大小 |
| --- | --- |
| Boot | `0x00000000–0x0000FFFF` · 64 KiB |
| App entry | `0x00010000` |
| App EBASE / INTBP | `0x00010200` / `0x00010400` |
| App general code | `0x00011000` |
| Code Flash end | `0x000FFFFF` |
| Boot IRQ / App IRQ | 256 / 512 entries |

- Boot 位址占用：12,848 bytes，實際連結程式與資料為 12,833 bytes。
- 64 KiB Boot 保留區剩餘：52,688 bytes。
- 當次建置數值記錄於 `DefaultBuild/image_summary.json`。
- 1 MiB Code Flash 共 38 個擦除 block。
- 前 64 KiB 採 8 KiB 擦除 block，後續採 32 KiB。寫入 page 為 256 bytes。
- App 封裝保留連結資料，間隙填入 `0xFF`，總長度對齊 256 bytes。不插入映像欄位。
- Boot 與 App 必須採相同分區。Boot16K、Boot32K 與 Boot64K 映像不可互換。

## 自訂協定與有效性

1. 在 `UserProtocol_Init()` 初始化自訂狀態。
2. 在 `UserProtocol_Process()` 解析及驗證完整 I2C write。
3. 在 `UserProtocol_Poll()` 執行前景延後動作。
4. Boot 依產品協定呼叫 `Device_FlashInit()`，再使用 `Device_FlashErase(address)` 與 `Device_FlashWritePage(address, page)`。
5. 每次檢查回傳值，透過 `Device_FlashLastStatus()` 讀取 FCL 狀態。
6. 在 `UserImage_ValidateApplication(void)` 實作產品有效性條件，預設回傳 0。
7. Boot 的 `UserImage_UpdateActive(void)` 應在更新中回傳非零，防止交接 App。預設回傳 0。
8. 使用 `Device_I2cPublishReply()` 發布回覆，等待完整讀取及 `Device_I2cIdle()` 後才交接或重置。

Boot Flash API 保留對齊、範圍與 Boot 保護。App 不連結擦寫驅動。
未完成更新、復原及持久有效性標記由產品策略決定。

## 執行與返回 Boot

- Reset 先進 Boot，完成 RAM ECC、時脈初始化，再啟動 RIIC1 與 1 ms timer。
- Timer ISR 累加計數及舉旗，前景每秒更新獨立的 `g_u32_counter`。
- 3 秒後自動交接 App 還需要：App 有效、I2C idle、未更新、無返回 Boot 請求，以及本次 Boot 未收到完整 write。
- 空白協定不回覆命令、不改寫 Flash。未備妥回覆的 read 僅回傳 `0xFF`。
- App 應在自訂命令回覆完成後呼叫 `Device_ReturnToBoot()`。該函式將請求存入共用 RAM 後重置，Boot 消費一次並留在 Boot。
- 一般 `RH850_software_reset()` 不會要求停留 Boot。
- Boot 關閉 Log。可選 App UART0 Log 使用 P0_2 TX、P0_3 RX。啟用後 Z/z、X/x 在匯流排 idle 時執行前景一般重置。

## 硬體與函式庫條件

- SDA/SCL 需要適當外接上拉及共地。100 Ω 串聯電阻不等於上拉。
- 沿用既有 S1 EVM 的 RIIC1 路由。Jumper 與可選 UART 接線依所選 EVM 確認。
- 保留工程本地 Renesas FCL Type T01 V2.13 及原廠聲明。
- Flash 操作由複製至 RAM 的 FCL 執行，期間遮蔽中斷。Host 必須容許 busy 時間。
- 假設預設 `CKDIVMD=1`。修改 Option Byte 時須核對 FCL 時脈計算。
- 範例操作不包含 Option Byte、security ID、lock bit 及 Data Flash。
- 編譯與軟體檢查不代表實板 I2C、Flash、重置及冷啟動驗證。

## 參考

- [RH850/F1KM-S1](https://www.renesas.com/en/products/rh850-f1km-s1)
- [RH850/F1KH、F1KM Datasheet](https://www.renesas.com/en/document/dst/rh850f1kh-rh850f1km-datasheet)
- [CS+ RH850 下載設定](https://tool-support.renesas.com/autoupdate/support/onlinehelp/csp/V6.00.00/CS%2B.chm/DebugTool-RH850.chm/Output/db_kinou_prog5-nav-1.html)

<!-- CODE-SIZE:BEGIN -->
## 程式占用與分布

數值對應本範例的 DefaultBuild。修改專案後，以當次 map 為準。

| 項目 | Bytes |
| --- | ---: |
| 配對 Boot 保留區 | 65,536 |
| 本角色可用 Flash 分區 | 65,536 |
| 連結 PROGRAM + ROMDATA | 12,833 |
| 連結位址占用，包含空隙 | 12,848 |
| 分區尾端剩餘連續空間 | 52,688 |

分區使用率：**19.60%**。

| 項目 | Flash bytes | 占目前位址占用 |
| --- | ---: | ---: |
| FCL ROM 段（R_FCL_*） | 5,621 | 43.75% |
| IRQ table | 1,024 | 7.97% |
| Reset、啟動與初始化表 | 832 | 6.48% |
| Flash API、geometry 與 FCL 支援 | 574 | 4.47% |
| Flash 讀取與 ECC-safe reader | 250 | 1.95% |
| ISR 包裝與 IRQ mask | 374 | 2.91% |
| 時脈、timer、CPU 與 Boot/App 交接 | 1,166 | 9.08% |
| I2C／UART 驅動與協定入口 | 2,372 | 18.46% |
| printf／retarget | 0 | 0.00% |
| C runtime／編譯器輔助 | 200 | 1.56% |
| 前景流程與自訂策略回呼 | 400 | 3.11% |
| 其他連結內容／物件間對齊 | 20 | 0.16% |
| 未存放資料的段間空隙 | 15 | 0.12% |
| 合計 | 12,848 | 100.00% |

- 比例以連結位址占用為分母，程式資料與段間空隙各計一次。
- FCL 列加總 R_FCL_* ROM 段，Flash API 包裝層另列。
- 0 表示未連結該項目，App 不連結 FCL 擦寫程式。
- FCL 的 RAM buffer 不算入 ROM code size。各項百分比四捨五入後，加總可能略異於 100%。

### RAM 配置，與 ROM 分開

| Section | RAM bytes | 占連結 RAM |
| --- | ---: | ---: |
| `.data.R` | 24 | 0.07% |
| `.bss` | 1,593 | 4.35% |
| `R_FCL_DATA.bss` | 176 | 0.48% |
| `.stack.bss` | 2,048 | 5.59% |
| `READ_RAM.bss` | 4,096 | 11.19% |
| `FCL_RESERVED.bss` | 28,672 | 78.32% |
| Linker RAMDATA 合計 | 36,609 | 100.00% |

共用的 16-byte 交接 cookie 另行固定保留，未包含在此 Linker RAMDATA 合計。

[占用資料](docs/data/code_size.json)
<!-- CODE-SIZE:END -->
