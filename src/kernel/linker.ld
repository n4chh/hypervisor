/*
 * Same standar as Linux kerenel:
 * kernel base -> 0xFFFFFFFF80000000
 * kernel text -> 0xFFFFFFFF80100000
 * Direct map (where heap allocates) -> 0xFFFF888000000000 - 0xFFFF88FFFFFFFFF
 * Ref??? Need to figure out which one is the most updated, claude found the first one, but during my google research I found the second one.
 * 	https://docs.kernel.org/arch/x86/x86_64/mm.html
 * 	https://www.kernel.org/doc/Documentation/x86/x86_64/mm.txt
 */

KERNEL_VADDR_BASE = 0xFFFFFFFF80000000;
KERNEL_VADDR_TEXT = 0xFFFFFFFF80100000;
/*
 * To dynamically grow the stack we can do it in the exception handler of the page fault
 * */
STACK_SIZE = 0x5000;

PHDRS {
	text PT_LOAD;
	data PT_LOAD;
	rodata PT_LOAD;
	bss PT_LOAD;

/* 
 * By setting up one readonly page up and down of our stack, the processor will raise a PageFault
 * if a stack's underflows/overflows occurs, protecting us from them.
 *
 * Notice no section has execution perms! (READ: 4, WRITE: 2, EXECUTE: 1)
 */
	__stackguard_upper PT_LOAD FLAGS(0);
	__stack PT_LOAD FLAGS(6);
	__stackguard_lower PT_LOAD FLAGS(0);
}

/*
 * 
 * Prefix 'l' in the section stands from large. In x86_64 medium code model, large globals are placed further away 
 * from  small globals.
 * So lbss is Large Block Symbol Section
 * Ref: https://lld.llvm.org/ELF/large_sections.html
 * */
SECTIONS {
	. = KERNEL_VADDR_TEXT;
	
	.text ALIGN(4K) : AT (ADDR(.text) - KERNEL_VADDR_BASE) {
		*(.text)
		*(.ltext)
	} :text

	.rodata ALIGN(4K) : AT (ADDR(.rodata) - KERNEL_VADDR_BASE) {
		/* TODO 
		 * Must investigate why we don't create a lrodata section
		 * */
		*(.rodata)
	} :rodata

	.data ALIGN(4K) : AT (ADDR(.data) - KERNEL_VADDR_BASE) {
		*(.data)
		*(.ldata)
	} :data

	.bss ALIGN(4K) : AT (ADDR(.bss) - KERNEL_VADDR_BASE) {
		*(COMMON)
		*(.bss)
		*(.lbss)
	} :bss

	__stackguard_upper ALIGN(4K) (NOLOAD) : AT (ADDR(__stackguard_upper) - KERNEL_VADDR_BASE) {
		. += 4K;
	} : __stackguard_upper

	__stack ALIGN(4K) (NOLOAD) : AT (ADDR(__stack) - KERNEL_VADDR_BASE) {
		. += STACK_SIZE;
	} : __stack

	__stackguard_lower ALIGN(4K) (NOLOAD) : AT(ADDR(__stackguard_lower) - KERNEL_VADDR_BASE) {
		__stackguard_lower = .;
		. += 4K;
	} : __stackguard_lower
}
