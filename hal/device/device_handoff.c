/*_____ I N C L U D E S ____________________________________________________*/
#include "r_smc_entry.h"
#include "device_platform.h"
#include "device_i2c.h"
#include "user_image.h"

/*_____ D E C L A R A T I O N S ____________________________________________*/
/*_____ D E F I N I T I O N S ______________________________________________*/
/*_____ M A C R O S ________________________________________________________*/
/*_____ F U N C T I O N S __________________________________________________*/
static void RequestReset(unsigned long request)
{
    volatile unsigned long *cookie;
    unsigned char retry;

    DI();
    cookie = (volatile unsigned long *)BOOT_APP_SHARED_RAM_ADDRESS;
    cookie[0] = BOOT_APP_SIGNATURE;
    cookie[1] = request;
    cookie[2] = ~request;
    cookie[3] = BOOT_APP_OWNER_BOOT;
    __syncp();
    for (retry = 0U; retry < 3U; retry++)
    {
        WPROTR.PROTCMD0 = 0xA5UL;
        RESCTL.SWRESA = 1UL;
        RESCTL.SWRESA = 0xFFFFFFFEUL;
        RESCTL.SWRESA = 1UL;
        __syncp();
    }
    for (;;)
    {
        NOP();
    }
}

void RH850_software_reset(void)
{
    RequestReset(0UL);
}

unsigned char Device_ReturnToBoot(void)
{
    unsigned long psw;

    psw = Device_IrqSave();
    if (!Device_I2cIdle())
    {
        Device_IrqRestore(psw);
        return 0U;
    }
    Device_I2cStop();
    RequestReset(BOOT_APP_ENTER_REQUEST);
    return 0U;
}

#if defined(DEVICE_ROLE_BOOT)
unsigned char Device_RunApplication(void)
{
    volatile unsigned long *cookie;
    unsigned long psw;

    if (UserImage_UpdateActive() || !Device_I2cIdle() || !UserImage_ValidateApplication())
    {
        return 0U;
    }
    psw = Device_IrqSave();
    if (!Device_I2cIdle())
    {
        Device_IrqRestore(psw);
        return 0U;
    }
    Device_I2cStop();
    R_Config_OSTM0_Stop();
    cookie = (volatile unsigned long *)BOOT_APP_SHARED_RAM_ADDRESS;
    cookie[0] = BOOT_APP_SIGNATURE;
    cookie[1] = 0UL;
    cookie[2] = 0xFFFFFFFFUL;
    cookie[3] = BOOT_APP_OWNER_APP;
    __syncp();
    Device_JumpAsm();
    return 0U;
}
#endif
