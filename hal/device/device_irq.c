/*_____ I N C L U D E S ____________________________________________________*/
#include "device_platform.h"
#include "device_irq.h"

/*_____ D E C L A R A T I O N S ____________________________________________*/
/*_____ D E F I N I T I O N S ______________________________________________*/
/*_____ M A C R O S ________________________________________________________*/
/*_____ F U N C T I O N S __________________________________________________*/
#if defined(DEVICE_ROLE_BOOT)
void Device_BootIrqMaskAll(void)
{
    /* Mask implemented EI channels before enabling only the Boot sources.
     * Masks follow the selected R7F701684 iodefine.h; reserved bits are kept.
     */
    INTC1.IMR0.UINT32 |= 0xFFFFFF00UL;
    INTC2.IMR1.UINT32 |= 0xFFFFFBFFUL;
    INTC2.IMR2.UINT32 |= 0x3FFFFFFFUL;
    INTC2.IMR3.UINT32 |= 0x0FFFC000UL;
    INTC2.IMR4.UINT32 |= 0xFFFFC0FFUL;
    INTC2.IMR5.UINT32 |= 0x00000FF7UL;
    INTC2.IMR6.UINT32 |= 0x7E0E4000UL;
    INTC2.IMR7.UINT32 |= 0x000F00F0UL;
    INTC2.IMR8.UINT32 |= 0x9FE70000UL;
    INTC2.IMR9.UINT32 |= 0x00000003UL;
    INTC2.IMR10.UINT32 |= 0x78000000UL;
    INTC2.IMR11.UINT32 |= 0x00000030UL;
    __syncp();
}
#endif
