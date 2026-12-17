# RH850/F1KM-S1 I2C Empty Boot — Boot64K

[繁體中文](README.md) | [English](README.en.md)

Independent CS+ project `Sample_Project_RH850_S1_I2C_Empty_Boot64K` for R7F701684, 100 pins, 1 MiB Code Flash.
The paired Boot partition is 64 KiB. The external crystal is 16 MHz and CPU clock is 120 MHz.

- RIIC1: SDA P8_0 (SC route 42$1), SCL P8_1 (SC route 43$1).
- Custom commands, handshaking and packet parsing are empty.
- Image validity and update state belong to the product implementation.
- There is no bundled image format, validation algorithm or update engine.
- ISP Tool, its Host bridge and Metadata are not dependencies.

## First use in CS+

1. Open `Sample_Project_RH850_S1_I2C_Empty_Boot64K.mtpj` in CS+ for CC.
2. Confirm target `R7F701684` and build mode `DefaultBuild`.
3. Select Rebuild Project and check the complete output, including pre/post-build validation.
4. Open and rebuild the [paired project](https://github.com/released/Sample_Project_RH850_S1_I2C_Empty_Boot64K_app/blob/main/README.en.md) separately.
5. Program Boot using its `*_program.mot` and App using its `*_program.hex`.
6. Start from Reset through Boot. Default validity returns 0, so execution stays in Boot until the product policy is implemented.

[Detailed CS+ and FCL guide in Traditional Chinese](docs/PROJECT_GUIDE.md) · [HTML](docs/PROJECT_GUIDE.html) · [PDF](docs/PROJECT_GUIDE.pdf)

## Source entry points

| File | Responsibility |
| --- | --- |
| `custom_func.c` | `hardware_init()` and foreground `loop()` |
| `boot_layout.h` | Partition, clock, I2C address and buffer size |
| `hal/protocol/user_protocol.c` | Empty `UserProtocol_Init/Process/Poll()` |
| `hal/image/user_image.c` | Empty `UserImage_ValidateApplication()` and Boot-only `UserImage_UpdateActive()` |
| `hal/i2c/device_i2c.c` | RIIC1 ISR transport, STOP-delimited requests and bounded replies |
| `hal/flash/device_flash.c` | Boot-only FCL initialization, erase and page programming |
| `hal/device/device_handoff.c` | Boot to App and reset request back to Boot |
| `.scfg`, `src/smc_gen` | Local Smart Configurator inputs and generated configuration |

## Partition and footprint

| Item | Address / size |
| --- | --- |
| Boot | `0x00000000–0x0000FFFF` · 64 KiB |
| App entry | `0x00010000` |
| App EBASE / INTBP | `0x00010200` / `0x00010400` |
| App general code | `0x00011000` |
| Code Flash end | `0x000FFFFF` |
| Boot IRQ / App IRQ | 256 / 512 entries |

- Boot occupied address span: 12,848 bytes; actual linked code/data: 12,833 bytes.
- Remaining capacity in the 64 KiB Boot reservation: 52,688 bytes.
- Current compiled sizes are recorded in `DefaultBuild/image_summary.json`.
- The 1 MiB Code Flash contains 38 erase blocks.
- The first 64 KiB uses 8 KiB erase blocks; subsequent blocks use 32 KiB. Programming uses 256-byte pages.
- App packaging preserves linked bytes and fills gaps with `0xFF`, aligned to 256 bytes. It inserts no image fields.
- Both projects must use the same partition. Boot16K, Boot32K and Boot64K images are not interchangeable.

## Custom protocol and validity

1. Initialize custom state in `UserProtocol_Init()`.
2. Parse and validate a complete I2C write in `UserProtocol_Process()`.
3. Perform foreground deferred actions in `UserProtocol_Poll()`.
4. In Boot, call `Device_FlashInit()`, then `Device_FlashErase(address)` and `Device_FlashWritePage(address, page)` as required by the product protocol.
5. Check each result. `Device_FlashLastStatus()` exposes the FCL status.
6. Implement `UserImage_ValidateApplication(void)` using the product's own acceptance criteria. It defaults to 0.
7. In Boot, implement `UserImage_UpdateActive(void)` so an active update blocks App handoff. It defaults to 0.
8. Publish a reply with `Device_I2cPublishReply()`. Wait for full read completion and `Device_I2cIdle()` before handoff/reset.

Boot Flash APIs preserve alignment, range and Boot protection checks. App does not link the erase/program driver.
Incomplete updates, recovery and persistent validity are product-owned decisions.

## Runtime and return to Boot

- Reset starts Boot, initializes RAM ECC and clocks, then starts RIIC1 and the 1 ms timer.
- Timer ISR increments counters and sets a foreground flag. The foreground updates an independent `g_u32_counter` once per second.
- Automatic App handoff after 3 seconds additionally requires validity, idle I2C, no active update, no return request and no complete write in that Boot episode.
- Empty protocol hooks do not reply or modify Flash. A read without a prepared reply returns `0xFF`.
- App must call `Device_ReturnToBoot()` after its custom command reply completes. The function stores a request in shared RAM and resets; Boot consumes it once and stays in Boot.
- A normal `RH850_software_reset()` does not request Boot residency.
- Boot logging is disabled. Optional App UART0 logging uses P0_2 TX and P0_3 RX. With logging enabled, Z/z and X/x request a foreground normal reset on an idle bus.

## Hardware and library conditions

- SDA/SCL need suitable external pull-ups and a common Host ground. A 100 Ω series resistor is not a pull-up.
- The existing S1 EVM RIIC1 route is retained. Board jumpers and optional UART wiring follow the selected EVM.
- The project-local Renesas FCL Type T01 V2.13 and its notices are retained.
- FCL runs its copied RAM code with interrupts masked during Flash operations. The Host must tolerate busy intervals.
- Default `CKDIVMD=1` is assumed. Custom Option Bytes require reviewing the FCL clock calculation.
- Option Bytes, security IDs, lock bits and Data Flash are outside this example's operations.
- Compilation and software checks do not establish physical I2C, Flash, reset or cold-start acceptance.

## References

- [RH850/F1KM-S1](https://www.renesas.com/en/products/rh850-f1km-s1)
- [RH850/F1KH, F1KM Datasheet](https://www.renesas.com/en/document/dst/rh850f1kh-rh850f1km-datasheet)
- [CS+ RH850 download settings](https://tool-support.renesas.com/autoupdate/support/onlinehelp/csp/V6.00.00/CS%2B.chm/DebugTool-RH850.chm/Output/db_kinou_prog5-nav-1.html)

<!-- CODE-SIZE:BEGIN -->
## Linked size and allocation

These values describe this example in DefaultBuild. After project changes, the current map is authoritative.

| Item | Bytes |
| --- | ---: |
| Paired Boot reservation | 65,536 |
| This role’s Flash partition | 65,536 |
| Linked PROGRAM + ROMDATA | 12,833 |
| Occupied address span, including gaps | 12,848 |
| Remaining contiguous partition space | 52,688 |

Partition utilization: **19.60%**.

| Component | Flash bytes | % of occupied span |
| --- | ---: | ---: |
| FCL ROM sections (R_FCL_*) | 5,621 | 43.75% |
| IRQ table | 1,024 | 7.97% |
| Reset, startup and initialization tables | 832 | 6.48% |
| Flash API, geometry and FCL support | 574 | 4.47% |
| Flash read and ECC-safe reader | 250 | 1.95% |
| ISR wrappers and IRQ masks | 374 | 2.91% |
| Clock, timer, CPU and Boot/App handoff | 1,166 | 9.08% |
| I2C/UART drivers and protocol hooks | 2,372 | 18.46% |
| printf/retarget | 0 | 0.00% |
| C runtime/compiler support | 200 | 1.56% |
| Foreground flow and user policy hooks | 400 | 3.11% |
| Other linked content/inter-object alignment | 20 | 0.16% |
| Section gaps without stored data | 15 | 0.12% |
| Total | 12,848 | 100.00% |

- Percentages use the occupied address span as denominator. Stored bytes and section gaps are accounted once.
- The FCL row sums R_FCL_* ROM sections. Flash API wrappers are separate.
- Zero indicates that the component is not linked. App does not link FCL erase/program code.
- FCL RAM buffers are not ROM code size. Rounded percentage totals may differ slightly from 100%.

### RAM allocation, separate from ROM

| Section | RAM bytes | % of linked RAM |
| --- | ---: | ---: |
| `.data.R` | 24 | 0.07% |
| `.bss` | 1,593 | 4.35% |
| `R_FCL_DATA.bss` | 176 | 0.48% |
| `.stack.bss` | 2,048 | 5.59% |
| `READ_RAM.bss` | 4,096 | 11.19% |
| `FCL_RESERVED.bss` | 28,672 | 78.32% |
| Linker RAMDATA total | 36,609 | 100.00% |

The shared 16-byte handoff cookie is an additional fixed reservation outside this linker RAMDATA total.

[Size data](docs/data/code_size.json)
<!-- CODE-SIZE:END -->
