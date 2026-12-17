/*_____ I N C L U D E S ____________________________________________________*/
#include "user_image.h"
#include "device_platform.h"

/*_____ D E C L A R A T I O N S ____________________________________________*/
/*_____ D E F I N I T I O N S ______________________________________________*/
/*_____ M A C R O S ________________________________________________________*/
/*_____ F U N C T I O N S __________________________________________________*/
unsigned char UserImage_ValidateApplication(void)
{
    /* Supply the product's image-validity policy before permitting handoff. */
    return 0U;
}

#if defined(DEVICE_ROLE_BOOT)
unsigned char UserImage_UpdateActive(void)
{
    /* An active custom update must prevent automatic App handoff. */
    return 0U;
}
#endif
