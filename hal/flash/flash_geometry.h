#ifndef S1_FLASH_GEOMETRY_H
#define S1_FLASH_GEOMETRY_H
#include "boot_layout.h"
#define DEVICE_FLASH_BLOCK_COUNT (38UL)
unsigned char Device_FlashBlockAllowed(unsigned long address, unsigned long *index);
unsigned char Device_FlashPageAllowed(unsigned long address);
unsigned long Device_FlashBlockSize(unsigned long address);
unsigned char Device_FlashInit(void);
unsigned char Device_FlashErase(unsigned long address);
unsigned char Device_FlashWritePage(unsigned long address, const unsigned char *data);
unsigned long Device_FlashLastStatus(void);
#endif
