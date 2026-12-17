#ifndef S1_USER_PROTOCOL_H
#define S1_USER_PROTOCOL_H
#include "r_cg_macrodriver.h"
void UserProtocol_Init(void);
void UserProtocol_Process(const unsigned char *request, unsigned short request_size);
void UserProtocol_Poll(void);
#endif
