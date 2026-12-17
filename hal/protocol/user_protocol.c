/*_____ I N C L U D E S ____________________________________________________*/
#include "user_protocol.h"
#include "device_i2c.h"
#include "device_platform.h"
#if defined(DEVICE_ROLE_BOOT)
#include "flash_geometry.h"
#endif

/*_____ D E C L A R A T I O N S ____________________________________________*/
/*_____ D E F I N I T I O N S ______________________________________________*/
/*_____ M A C R O S ________________________________________________________*/
/*_____ F U N C T I O N S __________________________________________________*/
void UserProtocol_Init(void)
{
    /* Initialize the application-specific parser here. */
}

void UserProtocol_Process(const unsigned char *request, unsigned short request_size)
{
    /* Intentionally empty: no wire commands, handshake, erase or reset policy.
     * Parse/validate a complete transaction here, then call the local APIs.
     * Never run Flash operations or protocol parsing inside an ISR.
     */
    (void)request;
    (void)request_size;
}

void UserProtocol_Poll(void)
{
    /* Implement deferred actions here, after a complete reply and bus release. */
}
