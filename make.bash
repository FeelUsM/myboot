
set -xueo pipefail

nasm -f bin mbr.asm -o mbr.bin
nasm -f bin mbr-next.asm -o mbr-next.bin -l mbr-next.lst

FS_POS=$(awk '/MBR_NEXT_NUM_SECTORS/ {print $3 + 1}' mbr-next.inc)
MBR_NEXT_SIZE=$(awk '/MBR_NEXT_NUM_SECTORS/ {print $3}'     mbr-next.inc)

# Пустой образ
dd if=/dev/zero of=fat32.img bs=1M count=64

# MBR-таблица разделов: один раздел типа 0xEF (EFI System), bootable
# 2048 секторов пропуска (1 МиБ) — стандартное выравнивание
sfdisk fat32.img <<EOF
label: dos
start=$FS_POS, size=+, type=ef, bootable
EOF

# форматируем FAT32
mkfs.fat -F 32 --offset=$FS_POS -s 8 fat32.img

# ВАЖНО: пишем ТОЛЬКО 446 байт в сектор 0 — таблица разделов остаётся целой!
dd if=mbr.bin of=fat32.img bs=1 count=446 conv=notrunc
# 2. Пишем next.bin в LBA 1..3 (смещение 512 байт, 3 сектора)
dd if=mbr-next.bin of=fat32.img bs=512 seek=1 count=$MBR_NEXT_SIZE conv=notrunc

pushd root
bash make.bash
popd

if true; then # MBR mode
	# https://chat.deepseek.com/share/hhqh95kfciu7uwllup
	LOOP=$(sudo losetup -Pf --show --direct-io=on fat32.img)
	echo LOOP=$LOOP
	sudo mkdir -p mnt
	sudo mount ${LOOP}p1 mnt

	# Копируем EFI-файлы (для UEFI-загрузки)
	# sudo mkdir -p mnt/EFI/BOOT
	# sudo cp root/*.EFI mnt/EFI/BOOT/
	sudo cp root/*.BIN mnt

	sudo umount mnt
	sudo losetup -d $LOOP
fi

# зписываем на флешку
# sudo umount /dev/sdb* 2>/dev/null
# sudo dd if=fat32.img of=/dev/sdb bs=4M status=progress conv=fsync
# sudo sync

# QEMU MBR
# qemu-system-i386 -drive file=fat32.img,format=raw,if=ide,cache=none

# QEMU BOOTX64.EFI
# cp /usr/share/OVMF/OVMF_VARS_4M.fd ./my_vars.fd
# qemu-system-x86_64 \
#   -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd \
#   -drive if=pflash,format=raw,file=./my_vars.fd \
#   -drive format=raw,file=fat32.img

# QEMU BOOTIA32.EFI
# cp /usr/share/OVMF/OVMF32_VARS_4M.fd ./my_vars32.fd
# qemu-system-i386 \
#   -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF32_CODE_4M.fd \
#   -drive if=pflash,format=raw,file=./my_vars32.fd \
#   -drive format=raw,file=fat32.img