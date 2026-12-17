/*_____ I N C L U D E S ____________________________________________________*/
#include "device_i2c.h"
#include "device_platform.h"
#include "Config_RIIC1.h"
#include <string.h>

/*_____ D E C L A R A T I O N S ____________________________________________*/
static unsigned char g_rx[DEVICE_I2C_BUFFER_SIZE];
static unsigned char g_tx[DEVICE_I2C_BUFFER_SIZE];
static volatile unsigned short g_rx_size;
static volatile unsigned short g_tx_size;
static volatile unsigned short g_tx_loaded;
static volatile unsigned char g_rx_ready;
static volatile unsigned char g_tx_ready;
static volatile unsigned char g_addressed;
static volatile unsigned char g_reading;
static volatile unsigned char g_overflow;
static volatile unsigned char g_nack_seen;
static volatile unsigned char g_reply_complete;
static volatile unsigned char g_bus_active;
volatile unsigned long g_i2c_error_count;
volatile unsigned long g_i2c_drop_count;

/*_____ D E F I N I T I O N S ______________________________________________*/
/*_____ M A C R O S ________________________________________________________*/
/*_____ F U N C T I O N S __________________________________________________*/
void R_Config_RIIC1_Create_UserInit(void)
{
}

static void NackNext(void)
{
    RIIC1.MR3.UINT32 |= _RIIC_ACKBT_BIT_MODIFICATION_ENABLED;
    RIIC1.MR3.UINT32 |= _RIIC_NACK_TRANSMISSION;
}

static void Address(void)
{
    g_addressed = 1U;
    g_bus_active = 1U;
    g_reading = (unsigned char)((RIIC1.CR2.UINT32 & _RIIC_TRANSMIT_MODE) != 0UL);
    g_nack_seen = 0U;
    g_reply_complete = 0U;
    g_tx_loaded = 0U;
    RIIC1.MR3.UINT32 |= _RIIC_ACKBT_BIT_MODIFICATION_ENABLED;
    RIIC1.MR3.UINT32 &= (unsigned long)~_RIIC_NACK_TRANSMISSION;
    if (g_reading)
    {
        g_overflow = 0U;
    }
    if (!g_reading)
    {
        g_overflow = (unsigned char)(g_rx_ready || g_tx_ready);
        if (!g_overflow)
        {
            g_rx_size = 0U;
        }
        if (g_overflow)
        {
            NackNext();
        }
    }
}

static void ReceiveByte(void)
{
    unsigned char byte;

    if ((RIIC1.SR2.UINT32 & _RIIC_RECEIVE_COMPLETE) == 0UL)
    {
        return;
    }
    byte = (unsigned char)RIIC1.DRR.UINT32;
    if (!g_addressed)
    {
        Address();
        return;
    }
    if (!g_reading && !g_overflow)
    {
        if (g_rx_size < DEVICE_I2C_BUFFER_SIZE)
        {
            g_rx[g_rx_size++] = byte;
        }
        else
        {
            g_overflow = 1U;
            NackNext();
        }
    }
}

#pragma interrupt Device_I2cRxIsr(enable=false, fpu=true, callt=false)
void Device_I2cRxIsr(void)
{
    ReceiveByte();
}

#pragma interrupt Device_I2cTxIsr(enable=false, fpu=true, callt=false)
void Device_I2cTxIsr(void)
{
    unsigned char byte;

    if (!g_addressed)
    {
        Address();
    }
    if (!g_reading || g_nack_seen || (RIIC1.SR2.UINT32 & _RIIC_NACK_DETECTED))
    {
        return;
    }
    byte = 0xFFU;
    if (g_tx_ready && g_tx_loaded < g_tx_size)
    {
        byte = g_tx[g_tx_loaded];
    }
    RIIC1.DRT.UINT32 = byte;
    if (g_tx_loaded <= DEVICE_I2C_BUFFER_SIZE)
    {
        g_tx_loaded++;
    }
}

#pragma interrupt Device_I2cEndIsr(enable=false, fpu=true, callt=false)
void Device_I2cEndIsr(void)
{
    RIIC1.SR2.UINT32 &= (unsigned long)~_RIIC_TRANSMIT_END;
}

#pragma interrupt Device_I2cEventIsr(enable=false, fpu=true, callt=false)
void Device_I2cEventIsr(void)
{
    unsigned long flags;
    unsigned short completed;
    volatile unsigned char discarded;

    flags = RIIC1.SR2.UINT32;
    if (flags & (_RIIC_ARBITRATION_LOST | _RIIC_TIMEOUT_DETECTED))
    {
        g_i2c_error_count++;
        g_overflow = 1U;
        g_reply_complete = 0U;
        RIIC1.SR2.UINT32 &= (unsigned long)~(_RIIC_ARBITRATION_LOST | _RIIC_TIMEOUT_DETECTED);
    }
    if ((flags & _RIIC_NACK_DETECTED) && !g_nack_seen)
    {
        g_nack_seen = 1U;
        completed = g_tx_loaded;
        /* Account for the DRT byte that may not have left the double buffer. */
        if (completed && !(flags & _RIIC_TRANSMIT_DATA_EMPTY))
        {
            completed--;
        }
        if (g_reading && g_tx_ready && !g_overflow && completed >= g_tx_size)
        {
            g_reply_complete = 1U;
        }
        discarded = (unsigned char)RIIC1.DRR.UINT32;
        (void)discarded;
        /* Keep NACKF latched through STOP; never spin inside an ISR. */
        RIIC1.IER.UINT32 &= (unsigned long)~_RIIC_NACK_RECEPTION_INT_ENABLE;
    }
    if (flags & _RIIC_STOP_CONDITION_DETECTED)
    {
        if (!g_reading)
        {
            ReceiveByte();
            if (!g_overflow && g_rx_size && !g_rx_ready)
            {
                g_rx_ready = 1U;
            }
            else if (g_overflow)
            {
                g_i2c_drop_count++;
            }
        }
        else if (g_reply_complete)
        {
            g_tx_ready = 0U;
        }
        g_addressed = 0U;
        g_bus_active = 0U;
        RIIC1.SR2.UINT32 &= (unsigned long)~(_RIIC_STOP_CONDITION_DETECTED | _RIIC_NACK_DETECTED);
        RIIC1.IER.UINT32 |= _RIIC_NACK_RECEPTION_INT_ENABLE;
        RIIC1.MR3.UINT32 &= (unsigned long)~_RIIC_NACK_TRANSMISSION;
    }
    if (flags & _RIIC_START_CONDITION_DETECTED)
    {
        /* Requests are STOP-delimited. A repeated START aborts an unfinished write. */
        if (g_bus_active && !g_reading && g_rx_size)
        {
            g_i2c_drop_count++;
        }
        g_addressed = 0U;
        g_bus_active = 1U;
        RIIC1.SR2.UINT32 &= (unsigned long)~_RIIC_START_CONDITION_DETECTED;
    }
    __syncp();
}

void Device_I2cInit(void)
{
    g_rx_size = 0U;
    g_tx_size = 0U;
    g_rx_ready = 0U;
    g_tx_ready = 0U;
    g_addressed = 0U;
    g_bus_active = 0U;
    g_overflow = 0U;
    g_nack_seen = 0U;
    g_reply_complete = 0U;
    R_Config_RIIC1_Create();
    RIIC1.SAR0.UINT32 = (unsigned long)DEVICE_I2C_ADDRESS << 1;
    R_Config_RIIC1_Start();
}

void Device_I2cStop(void)
{
    R_Config_RIIC1_Stop();
}

unsigned char Device_I2cIdle(void)
{
    return (unsigned char)(!g_bus_active && !g_rx_ready && !g_tx_ready &&
        !(RIIC1.CR2.UINT32 & _RIIC_BUS_BUSY));
}

unsigned char Device_I2cTakeRequest(unsigned char *out, unsigned short *size)
{
    unsigned long psw;

    if (out == 0 || size == 0)
    {
        return 0U;
    }
    psw = Device_IrqSave();
    if (!g_rx_ready || g_bus_active)
    {
        Device_IrqRestore(psw);
        return 0U;
    }
    *size = g_rx_size;
    memcpy(out, g_rx, *size);
    g_rx_ready = 0U;
    Device_IrqRestore(psw);
    return 1U;
}

unsigned char Device_I2cPublishReply(const unsigned char *data, unsigned short size)
{
    unsigned long psw;

    if (data == 0 || size == 0U || size > DEVICE_I2C_BUFFER_SIZE)
    {
        return 0U;
    }
    psw = Device_IrqSave();
    if (!Device_I2cIdle())
    {
        Device_IrqRestore(psw);
        return 0U;
    }
    memcpy(g_tx, data, size);
    g_tx_size = size;
    g_tx_ready = 1U;
    Device_IrqRestore(psw);
    return 1U;
}
