
set -xueo pipefail

fasm hello-efi.asm BOOTX64.EFI
fasm hello-efi-32.asm BOOTIA32.EFI

nasm -f bin BOOT.ASM -o BOOT.BIN
