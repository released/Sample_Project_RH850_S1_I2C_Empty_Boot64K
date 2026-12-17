#ifndef S1_DEVICE_I2C_H
#define S1_DEVICE_I2C_H
#include "r_cg_macrodriver.h"
#include "boot_layout.h"
void Device_I2cInit(void);
void Device_I2cStop(void);
unsigned char Device_I2cIdle(void);
unsigned char Device_I2cTakeRequest(unsigned char *out, unsigned short *size);
unsigned char Device_I2cPublishReply(const unsigned char *data, unsigned short size);
void Device_I2cRxIsr(void);
void Device_I2cTxIsr(void);
void Device_I2cEventIsr(void);
void Device_I2cEndIsr(void);
extern volatile unsigned long g_i2c_error_count;
extern volatile unsigned long g_i2c_drop_count;
#endif
