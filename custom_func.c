/*_____ I N C L U D E S ____________________________________________________*/
#include "r_smc_entry.h"
#include "custom_func.h"
#include "misc_config.h"
#include "retarget.h"
#include "device_platform.h"
#include "device_i2c.h"
#include "user_protocol.h"
#include "user_image.h"
#include "device_irq.h"

/*_____ D E C L A R A T I O N S ____________________________________________*/
volatile UART_MANAGER_T UART0Manager;
volatile unsigned long g_u32_counter;
static volatile unsigned long g_tick;
static volatile unsigned short g_timer_count;
static volatile unsigned char g_timer_1000ms;
static unsigned char g_request[DEVICE_I2C_BUFFER_SIZE];
#if defined(DEVICE_ROLE_BOOT)
static unsigned char g_stay_in_boot;
static unsigned char g_request_seen;
#endif

/*_____ D E F I N I T I O N S ______________________________________________*/
/*_____ M A C R O S ________________________________________________________*/
/*_____ F U N C T I O N S __________________________________________________*/
unsigned long get_tick(void)
{
    return g_tick;
}

void Device_TickIsr(void)
{
    g_tick++;
    g_timer_count++;
    if (g_timer_count >= 1000U)
    {
        g_timer_count = 0U;
        g_timer_1000ms = 1U;
    }
}

void ostmr_1ms_IRQ(void)
{
    Device_TickIsr();
}

void tmr_1ms_IRQ(void)
{
}

void UARTx_ErrorCheckProcess(unsigned char value)
{
    UART0Manager.g_uart0rxerr = value;
}

void UARTx_Process(unsigned char value)
{
    /* Console reset requests are handled only in the foreground. */
    UART0Manager.g_uart0rxbuf = value;
}

int SendChar(unsigned char value)
{
#if DEVICE_LOG_ENABLE && defined(DEVICE_ROLE_APP)
    unsigned long guard;

    guard = 100000UL;
    while ((RLN30.LST & _UART_TRANSMISSION_OPERATED) && guard)
    {
        guard--;
    }
    if (guard)
    {
        RLN30.LUTDR.UINT16 = value;
        return (int)value;
    }
#else
    (void)value;
#endif
    return -1;
}

void hardware_init(void)
{
    volatile unsigned long *cookie;
#if defined(DEVICE_ROLE_BOOT)
    unsigned long request;
#endif

    DI();
#if defined(DEVICE_ROLE_BOOT)
    Device_BootIrqMaskAll();
#endif
    cookie = (volatile unsigned long *)BOOT_APP_SHARED_RAM_ADDRESS;
#if defined(DEVICE_ROLE_BOOT)
    request = 0UL;
    if (cookie[0] == BOOT_APP_SIGNATURE && cookie[2] == ~cookie[1])
    {
        request = cookie[1];
    }
    g_stay_in_boot = (unsigned char)(request == BOOT_APP_ENTER_REQUEST);
    cookie[0] = BOOT_APP_SIGNATURE;
    cookie[1] = 0UL;
    cookie[2] = 0xFFFFFFFFUL;
    cookie[3] = BOOT_APP_OWNER_BOOT;
    RESCTL.RESFC = 0x00000200UL;
    __syncp();
    R_CGC_Create();
#else
    if (cookie[0] != BOOT_APP_SIGNATURE || cookie[1] != 0UL ||
        cookie[2] != 0xFFFFFFFFUL || cookie[3] != BOOT_APP_OWNER_APP)
    {
        /* Debug entry at App without Boot is not a valid clock/IRQ handoff. */
        RH850_software_reset();
    }
#endif
    R_Config_OSTM0_Create();
    Device_I2cInit();
#if DEVICE_LOG_ENABLE && defined(DEVICE_ROLE_APP)
    R_Config_UART0_Create();
    R_Config_UART0_Start();
    INTC2.ICRLIN30UR0.BIT.MKRLIN30UR0 = 1U;
    INTC2.ICRLIN30UR1.BIT.MKRLIN30UR1 = 1U;
    INTC2.ICRLIN30UR2.BIT.MKRLIN30UR2 = 1U;
#endif
    if (!Device_ReadPrepare())
    {
        for (;;)
        {
            NOP();
        }
    }
    UserProtocol_Init();
    R_Config_OSTM0_Start();
    EI();
}

void loop(void)
{
    unsigned short size;
    unsigned long psw;
    unsigned char elapsed;
#if DEVICE_LOG_ENABLE && defined(DEVICE_ROLE_APP)
    unsigned char key;
    int ret;
#endif

    if (Device_I2cTakeRequest(g_request, &size))
    {
#if defined(DEVICE_ROLE_BOOT)
        /* Any request disables automatic handoff for this boot episode. */
        g_request_seen = 1U;
#endif
        UserProtocol_Process(g_request, size);
    }
    UserProtocol_Poll();
    psw = Device_IrqSave();
    elapsed = g_timer_1000ms;
    g_timer_1000ms = 0U;
    Device_IrqRestore(psw);
    if (elapsed)
    {
        g_u32_counter++;
#if DEVICE_LOG_ENABLE && defined(DEVICE_ROLE_APP)
        ret = tiny_printf("ALIVE counter=%lu\r\n", g_u32_counter);
        if (ret < 1)
        {
            UART0Manager.g_uart0rxerr = 1U;
        }
#endif
    }
#if DEVICE_LOG_ENABLE && defined(DEVICE_ROLE_APP)
    if (RLN30.LST & 0x10U)
    {
        UART0Manager.g_uart0rxbuf = (unsigned char)RLN30.LURDR.UINT16;
        RLN30.LST &= (unsigned char)~0x10U;
    }
    key = UART0Manager.g_uart0rxbuf;
    if (key == 'z' || key == 'Z' || key == 'x' || key == 'X')
    {
        if (Device_I2cIdle())
        {
            UART0Manager.g_uart0rxbuf = 0U;
            RH850_software_reset();
        }
    }
#endif
#if defined(DEVICE_ROLE_BOOT)
    if (!g_stay_in_boot && !g_request_seen && !UserImage_UpdateActive() &&
        get_tick() >= DEVICE_BOOT_HOLD_MS && Device_I2cIdle())
    {
        /* One validation attempt; invalid or interrupted images remain in Boot. */
        g_request_seen = 1U;
        (void)Device_RunApplication();
    }
#endif
}

void R_Config_OSTM0_Create_UserInit(void)
{
}

void R_Config_UART0_Create_UserInit(void)
{
}

void R_CGC_Create_UserInit(void)
{
}
