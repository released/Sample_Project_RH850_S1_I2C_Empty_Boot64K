#ifndef S1_DEVICE_PLATFORM_H
#define S1_DEVICE_PLATFORM_H

#include "r_cg_macrodriver.h"
#include "boot_layout.h"

#define BOOT_APP_SHARED_RAM_ADDRESS (0xFEDFFFF0UL)
#define BOOT_APP_SIGNATURE          (0x53314248UL)
#define BOOT_APP_ENTER_REQUEST      (0x454E5452UL)
#define BOOT_APP_OWNER_BOOT         (0xAAUL)
#define BOOT_APP_OWNER_APP          (0x55UL)

unsigned long Device_IrqSave(void);
void Device_IrqRestore(unsigned long psw);
void Device_InstructionSync(void);
unsigned long Device_ReadRomStart(void);
unsigned long Device_ReadRomSize(void);
void Device_JumpAsm(void);
#if defined(DEVICE_ROLE_BOOT)
unsigned char Device_RunApplication(void);
#endif
unsigned char Device_ReadPrepare(void);
unsigned char Device_FlashRead(unsigned long address, unsigned char *out, unsigned short size);
unsigned char Device_ReturnToBoot(void);
void RH850_software_reset(void);
unsigned long get_tick(void);
void Device_TickIsr(void);

#endif
