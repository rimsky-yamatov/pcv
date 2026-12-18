// PC-V desktop. A system ELF: the kernel loads /SYSTEM/GUI.ELF above the user
// programs and calls it; everything it needs from the kernel comes through the
// service table (svc.v), nothing else is shared.

fn main() {
	gui_main()
}
