/*_____ I N C L U D E S ____________________________________________________*/
#include "flash_geometry.h"

/*_____ D E C L A R A T I O N S ____________________________________________*/
/*_____ D E F I N I T I O N S ______________________________________________*/
/*_____ M A C R O S ________________________________________________________*/
/*_____ F U N C T I O N S __________________________________________________*/
unsigned long Device_FlashBlockSize(unsigned long address)
{
    return address < 0x10000UL ? 0x2000UL : 0x8000UL;
}

unsigned char Device_FlashBlockAllowed(unsigned long address, unsigned long *index)
{
    unsigned long size;

    if (index == 0 || address < DEVICE_APP_START || address >= DEVICE_CODE_FLASH_SIZE)
    {
        return 0U;
    }
    size = Device_FlashBlockSize(address);
    if ((address & (size - 1UL)) != 0UL)
    {
        return 0U;
    }
    if (address < 0x10000UL)
    {
        *index = address / 0x2000UL;
    }
    else
    {
        *index = 8UL + (address - 0x10000UL) / 0x8000UL;
    }
    return (unsigned char)(*index < DEVICE_FLASH_BLOCK_COUNT);
}

unsigned char Device_FlashPageAllowed(unsigned long address)
{
    return (unsigned char)(address >= DEVICE_APP_START &&
        address <= DEVICE_CODE_FLASH_SIZE - DEVICE_FLASH_PAGE_SIZE &&
        (address & (DEVICE_FLASH_PAGE_SIZE - 1U)) == 0UL);
}
