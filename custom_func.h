#ifndef S1_CUSTOM_FUNC_H
#define S1_CUSTOM_FUNC_H
#include "r_cg_macrodriver.h"
void hardware_init(void);
void loop(void);
void ostmr_1ms_IRQ(void);
void tmr_1ms_IRQ(void);
int SendChar(unsigned char value);
void UARTx_Process(unsigned char value);
void UARTx_ErrorCheckProcess(unsigned char value);
typedef struct
{
    unsigned char g_uart0rxbuf;
    unsigned char g_uart0rxerr;
} UART_MANAGER_T;
extern volatile UART_MANAGER_T UART0Manager;
extern volatile unsigned long g_u32_counter;
#endif
