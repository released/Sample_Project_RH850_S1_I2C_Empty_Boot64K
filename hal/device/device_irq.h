#ifndef S1_DEVICE_IRQ_H
#define S1_DEVICE_IRQ_H

/*_____ I N C L U D E S ____________________________________________________*/
#include "boot_layout.h"

/*_____ D E C L A R A T I O N S ____________________________________________*/
/*_____ D E F I N I T I O N S ______________________________________________*/
/*_____ M A C R O S ________________________________________________________*/
/*_____ F U N C T I O N S __________________________________________________*/
#if defined(DEVICE_ROLE_BOOT)
void Device_BootIrqMaskAll(void);
#endif

#endif
