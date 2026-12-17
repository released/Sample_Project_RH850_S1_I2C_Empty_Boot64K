#ifndef S1_USER_IMAGE_H
#define S1_USER_IMAGE_H

/*_____ I N C L U D E S ____________________________________________________*/
#include "boot_layout.h"

/*_____ D E C L A R A T I O N S ____________________________________________*/
/*_____ D E F I N I T I O N S ______________________________________________*/
/*_____ M A C R O S ________________________________________________________*/
/*_____ F U N C T I O N S __________________________________________________*/
unsigned char UserImage_ValidateApplication(void);
#if defined(DEVICE_ROLE_BOOT)
unsigned char UserImage_UpdateActive(void);
#endif

#endif
