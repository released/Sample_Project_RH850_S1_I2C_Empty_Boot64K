# RH850/F1KM-S1 I2C 空殼 Boot：Boot64K 整合指南

[工程入口](../README.md) · [English README](../README.en.md) · [HTML](PROJECT_GUIDE.html) · [PDF](PROJECT_GUIDE.pdf)

## 1. 工程與責任

- 本工程：`Sample_Project_RH850_S1_I2C_Empty_Boot64K`。
- [配對工程](https://github.com/released/Sample_Project_RH850_S1_I2C_Empty_Boot64K_app/blob/main/README.md)：獨立來源、SCFG、工程設定與輸出。
- MCU：R7F701684，100-pin，1 MiB Code Flash。
- IDE：CS+ for CC，CC-RH，目標顯示 `R7F701684`。
- 外部晶體 16 MHz，CPU 120 MHz，OSTM0 每 1 ms 中斷。
- 封包、握手、映像驗證及更新策略均由自訂協定實作。

```mermaid
flowchart TD
    accTitle: S1 空殼啟動與交接
    accDescr: Reset 進入 Boot，初始化 RAM ECC 與周邊。自訂有效性回呼同意且沒有活動更新或 I2C 交易時才交接 App。App 可在回覆完成後要求重置回 Boot。
    A[Reset 與 RAM ECC] --> B[Boot 時脈 RIIC1 OSTM0]
    B --> C{有效且允許交接}
    C -->|否| D[Boot 前景協定空殼]
    C -->|是| E[停止周邊 設定 EBASE INTBP]
    E --> F[App startup 與前景協定]
    F --> G[完整回覆後 ReturnToBoot]
    G --> A
```

`main.c` 呼叫 `hardware_init()` 後持續執行 `loop()`。

Boot 保留 256-entry IRQ table，涵蓋 RIIC1 的 240–243 channel。App 仍使用獨立的 512-entry table。

選定時脈來源為 `generated_projection/evm_clock.c`：

- 沿用既有 S1 的 16 MHz / CPU120 投影。
- 原始 SC 時脈檔不直接連結。
- OSTM0 保留 60,000 個來源時脈的 1 ms 設定。

Timer ISR 計數並舉旗，前景更新獨立 counter，不在 ISR 輸出 Log。

## 2. 接線與 I2C 交易

| 功能 | Port / SC route | 設定 |
| --- | --- | --- |
| SDA | P8_0 / 42$1 | RIIC1SDA，開汲極 |
| SCL | P8_1 / 43$1 | RIIC1SCL，開汲極 |
| 位址 | `DEVICE_I2C_ADDRESS` | 7-bit `0x20` |
| 緩衝區 | `DEVICE_I2C_BUFFER_SIZE` | RX / TX 各 512 bytes |
| 可選 App Log TX / RX | P0_2、P0_3 | `DEVICE_LOG_ENABLE=0` 預設關閉 |

- SDA/SCL 外接上拉至適當 I/O 電源，與 Host 共地。
- 串聯電阻不能取代 I2C 上拉。
- SCFG route 使用 SDA `42$1`、SCL `43$1`，是 SC 內部腳位識別。
- 不設定未知 LED 或電源腳位。可選 UART/USB 接線依既有 S1 EVM 確認。

目前 transport 以 **write → STOP → 前景處理 → read** 交接：

1. RIIC1 ISR 接收有界資料，STOP 才發布請求。
2. `Device_I2cTakeRequest()` 複製到前景 buffer。
3. `UserProtocol_Process(request, request_size)` 接收該完整 write。
4. 協定自行檢查命令、長度、序號、驗證及權限。
5. `Device_I2cPublishReply()` 複製回覆至 TX buffer。
6. 完整 read、最終 NACK 與 STOP 後才釋放回覆，並計入 DRT 預取。

- 未處理請求不會被後續 write 覆寫。
- 溢位或錯誤交易丟棄，不執行命令。
- 提早 NACK 不算完整回覆，後續 read 可從頭重讀。
- 無回覆的 read 僅傳回 `0xFF`，不代表協定成功。
- write 後直接 repeated START/read 不會發布前景請求；若自訂協定需要此行為，須調整 transport 交易邊界。
- 不包含永久 BUSY 自動復原或協定 timeout 策略。

## 3. 在 CS+ 建置與下載

1. 開啟 `Sample_Project_RH850_S1_I2C_Empty_Boot64K.mtpj`。
2. 確認裝置 `R7F701684`，選擇 `DefaultBuild`。
3. 選擇 **Rebuild Project**，確認編譯、連結與工程既有檢查均完成。
4. 另外重建配對工程，不共用其輸出目錄。
5. 檢查 `DefaultBuild/image_summary.json` 的分區、實際位址占用及角色。

| 角色 | 使用檔案 |
| --- | --- |
| Boot 燒錄 | `DefaultBuild/*_program.mot` |
| App 燒錄 | `DefaultBuild/*_program.hex` |
| 自訂 Host 傳輸 | `DefaultBuild/*_update.bin`，從 App base 起算 |
| 除錯符號 | `.abs` |

App `.mot` 與 `.abs` 不包含封裝填補。部署使用 `*_program.hex`：

1. 在除錯工具的 **Download File Settings → Download files → ...** 開啟設定。
2. App `.abs` 保留 Symbol download，取消 Object download。
3. 新增當次 `*_program.hex`，格式選 Intel HEX，offset 為 0。
4. 確認僅涵蓋 App 區，沒有 Boot 或 Option Byte 擦寫。
5. 先保有 Boot，再依 App 範圍下載 HEX。
6. 從 Reset 經 Boot 執行，不直接把 PC 設到 App `main()`。

供電、燒錄器與接線由實板設定確認。
未實作有效性時 Boot 會拒絕交接，App 本身不會因下載成功而自動執行。

Smart Configurator 重新產生後：

1. 保持相同 SCFG、16 MHz 與 RIIC1 腳位。
2. 不將生成的 `r_cg_main.c` 或第二份 IRQ table 加入工程。
3. 維持工程本地 `main.c`、`generated_projection/device_vectors.c` 及各 ISR 綁定。
4. 在 CS+ Rebuild，核對實際設定及連結結果。

## 4. Flash、RAM 與 IRQ

| 項目 | 選定範圍 |
| --- | --- |
| Boot | `0x00000000–0x0000FFFF` · 64 KiB |
| App entry | `0x00010000` |
| App EBASE / INTBP | `0x00010200` / `0x00010400` |
| App general code | `0x00011000` |
| Code Flash end | `0x000FFFFF` |
| Boot IRQ / App IRQ | 256 / 512 entries |
| Boot IRQ table | `0x00000200–0x000005FF` |
| Boot 一般程式起點 | `0x00000600` |
| 一般資料 / BSS / stack | 自 `0xFEDF0000` 起，stack 2 KiB |
| ECC-safe RAM reader | `0xFEDF7000–0xFEDF7FFF`，保留 4 KiB |
| FCL RAM | `0xFEDF8000–0xFEDFEFFF`，保留 28 KiB |
| Boot/App cookie | `0xFEDFFFF0–0xFEDFFFFF`，16 bytes |

- Boot 位址占用 12,848 bytes，實際程式與資料 12,833 bytes。
- 64 KiB Boot 保留區剩餘 52,688 bytes，加入自訂協定後須重新確認。
- Boot 保留 36 個連結根，包含尚未被空白協定呼叫的 FCL、交接及回覆 API。
- Boot 使用 256-entry table，App 使用 512-entry table。
- RIIC1 TI/EE/RI/TEI 為 IRQ 240/241/242/243，OSTM0 為 IRQ 84。
- Boot 先遮蔽裝置已實作的 EI channel，再由周邊初始化啟用所需來源。
- 新增 Boot IRQ 必須小於 256，並同步表格、綁定及檢查器。
- App 新增 IRQ 使用其獨立 512-entry table，不能直接縮成 Boot 表格。

Boot 的 CS+ 設定保留：

1. **Compile Options → Level of optimization → Code size precedence**。
2. Compile/Assemble 的 **Output additional information for optimization at time of linkage**。
3. **Link Options → Perform optimization at time of linkage → All**。
4. 執行起點設 `__reset_vector`，對應位址 0。
5. **Symbols excluded from optimization of unreferenced symbol deletion** 保留 `tools/boot_link_contract.json` 對應清單。

預留 API 是可用的 Flash/交接服務，尚未包含任何自訂協定。
不應以移除其連結根來宣稱完整 Boot 仍具有相同服務容量。

## 5. FCL 使用順序

```mermaid
flowchart TD
    accTitle: 產品自訂協定與 Flash 服務邊界
    accDescr: 自訂協定決定請求及映像有效性。Boot 僅提供安全初始化與擦寫服務。每次操作須檢查結果，完成回覆且更新停止後才允許交接。
    A[自訂協定與更新策略] --> B[FlashInit 準備 FCL RAM]
    B --> C[逐 block 擦除]
    C --> D[逐 page 寫入]
    D --> E[產品自訂驗證]
    E --> F{結果可接受}
    F -->|否| G[保留 Boot 由產品決定復原]
    F -->|是| H[完成回覆 停止更新]
    H --> I[有效性同意後 RunApplication]
```

Boot startup 初始化自 `0xFEDE0000` 起的 96 KiB local RAM 及 32 KiB retention RAM，保留頂端 cookie。

1. 前景初始化時由 `Device_ReadPrepare()` 準備 RAM reader。
2. 自訂協定開始寫入前，呼叫 `Device_FlashInit()`。
3. 初始化依序執行 `R_FCL_Init()`、`R_FCL_CopySections()`、`R_FCL_CMD_PREPARE_ENV`。
4. 確認 block 數、末位址與 Boot/App 擦除邊界。
5. 對 App 區呼叫 `Device_FlashErase(byte_address)`；adapter 會轉換成正確 block index。
6. 每次 `Device_FlashWritePage(byte_address, page)` 寫入 256 bytes，buffer 須 4-byte 對齊。
7. 每次結果非零才表示該操作成功，失敗時讀取 `Device_FlashLastStatus()`。
8. 需要讀回時使用 `Device_FlashRead(address, out, size)`，其 ECC-safe reader 避免直接讀取問題區。
9. 產品自行決定完成條件、有效性、回覆及斷電復原。

- 前 64 KiB 採 8 KiB 擦除 block，後續採 32 KiB，共 38 blocks。
- Flash API 拒絕 Boot 位址、未對齊或超出範圍的擦寫。
- FCL CPU 參數由 `DEVICE_CPU_MHZ=120` 提供。
- 保留 internal-handler 與 `R_FCL_NO_BFA_SWITCH` 設定。
- FCL RAM 程式負責 read / P-E mode 切換，整段操作遮蔽 IRQ，不在 Flash busy 中解析命令或輸出 Log。
- `FCL_user/fcl_cfg.h` 關閉不使用的組態、Option Byte、ID、Reset Vector 及 Security Flags 管理 API。
- 預設 `CKDIVMD=1`。修改時須依 FCL S1 說明重新核對 FCU 時脈。
- App 不連結 Flash 擦寫，須回 Boot 進行更新。

## 6. 僅有兩個空白策略回呼

`hal/image/user_image.c` 沒有固定格式、驗證演算法或更新引擎：

```c
unsigned char UserImage_ValidateApplication(void)
{
    /* Implement the product-specific acceptance policy here. */
    return 0U;
}

#if defined(DEVICE_ROLE_BOOT)
unsigned char UserImage_UpdateActive(void)
{
    /* Return nonzero while the custom update owns the image. */
    return 0U;
}
#endif
```

1. 自訂協定直接呼叫本地 Flash API，不經額外更新包裝層。
2. 有效性未實作時維持 0，不可僅因位址有資料便認可 App。
3. 更新進行中令 `UserImage_UpdateActive()` 回傳非零。
4. 產品自行維持重啟後仍可識別的更新失敗及有效性條件。
5. App 封裝不插入映像欄位。原始連結內容保留，空隙及最後一頁以 FF 填補。
6. Boot/App 仍須遵守入口、EBASE、INTBP 及實體 Flash/RAM 邊界。

## 7. App 返回 Boot 的埋入點

1. 在 App 的 `UserProtocol_Process()` 辨識自訂更新請求。
2. 透過 `Device_I2cPublishReply()` 發布協定所需回覆。
3. 在 `UserProtocol_Poll()` 等待回覆完整送達及 `Device_I2cIdle()`。
4. 呼叫 `Device_ReturnToBoot()`。
5. 該函式將 signature、request、反碼及 owner 寫入共用 16-byte RAM，執行軟體重置。
6. Boot 消費一次有效請求，保持 Boot 等待更新。

一般 `RH850_software_reset()` 不建立停留 Boot 請求。
啟用 App UART0 console 時 Z/z、X/x 也是一般重置。

Boot 的自動交接僅嘗試一次：

- 已經過 `DEVICE_BOOT_HOLD_MS=3000`。
- 沒有返回 Boot 請求，也未收到完整 I2C write。
- 沒有活動更新且 I2C idle。
- `UserImage_ValidateApplication()` 同意。

`Device_RunApplication()` 停止 RIIC1/OSTM0，寫入 App owner，切換 EBASE/INTBP 後跳轉 App startup。
App 保留對 Boot 交接 cookie 的檢查，不支援跳過 Boot 直接以 debugger 啟動。

## 8. 改變 Boot 分區

本工程已預設 Boot64K，不需先修改分區才能建立。

| Boot 保留 | `BOOT_FLASH_SIZE` | App entry | EBASE | INTBP | 一般程式 |
| --- | --- | --- | --- | --- | --- |
| 16 KiB | `0x00004000UL` | `0x00004000` | `0x00004200` | `0x00004400` | `0x00005000` |
| 32 KiB | `0x00008000UL` | `0x00008000` | `0x00008200` | `0x00008400` | `0x00009000` |
| 64 KiB | `0x00010000UL` | `0x00010000` | `0x00010200` | `0x00010400` | `0x00011000` |

1. 在配對兩個工程的 `boot_layout.h` 設定同一 `BOOT_FLASH_SIZE`。
2. 在 App 的 **Link Options → Section → Section start address** 更新 `APP_ENTRY`、`RESET`、`EIINTTBL.const` 及一般 ROM 群組起點，使用上表數值。
3. Boot 的 RESET 維持 0，EIINTTBL 維持 `0x200`，一般 ROM 群組維持 `0x600`。
4. 保留既有 RAM、reader、FCL 區域與連結根。
5. 分別在兩工程執行 Rebuild，核對生成的交接組合碼、map 與 image summary。
6. 重新產生 App BIN/HEX，不能沿用舊分區輸出。
7. 實板確認重置、交接及更新恢復後，才能交付部署。

工程既有 pre-build 依 `boot_layout.h` 投影 EBASE/INTBP 跳轉碼並驗證 linker 設定，不重設 SCFG。
`0x3000` 是 12 KiB，且不是本裝置低位址 8 KiB block 邊界，不列為可用 App 起點。

## 9. 檢查與來源

- 檢查 MCU、16 MHz/CPU120、RIIC1 腳位及 1 ms tick。
- 核對配對分區、IRQ table、cookie、FCL RAM 及 Boot 實際容量。
- 檢查完整回覆後才重置，Flash busy 時 Host 會等待。
- 實板驗證供電、I2C timing、Flash、冷啟動與中斷更新復原。
- 本工程尚未代表上述實板項目通過。

[RH850/F1KM-S1](https://www.renesas.com/en/products/rh850-f1km-s1) · [Datasheet](https://www.renesas.com/en/document/dst/rh850f1kh-rh850f1km-datasheet)

[新增產品硬體補遺](https://www.renesas.com/en/document/mah/rh850f1k-rh850f1km-users-manual-hardware-addendum-additional-products-rev130) · [FCL](https://www.renesas.com/en/document/apn/rh850-code-flash-libraries)

[CS+ 下載設定](https://tool-support.renesas.com/autoupdate/support/onlinehelp/csp/V6.00.00/CS%2B.chm/DebugTool-RH850.chm/Output/db_kinou_prog5-nav-1.html)

硬體補遺對照：R01UH0684EJ0130 的 100-pin pin assignment、S1 記憶體與 RIIC 路由。
Renesas SDK 與 FCL 保留原廠聲明及使用條件。
