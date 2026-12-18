#!/bin/bash

# Настройки подключения к хосту Klipper
REMOTE_USER="orangepi"
REMOTE_HOST="192.168.0.60"
REMOTE_PATH="/home/orangepi/klipper/out/klipper.bin"
LOCAL_TMP="/tmp/klipper_kobra.bin"

# Проверка передачи аргумента (имени устройства)
if [ -z "$1" ]; then
    echo "Ошибка: не указан накопитель."
    echo "Использование: $0 /dev/sdX"
    echo ""
    echo "Доступные съемные накопители:"
    lsblk -d -o NAME,SIZE,MODEL,TRAN | grep -E "usb|mmc"
    exit 1
fi

DEVICE="$1"
PARTITION="${DEVICE}1"

# Защита от случайного форматирования системного диска
if [ ! -b "$DEVICE" ]; then
    echo "Ошибка: устройство $DEVICE не существует."
    exit 1
fi

if [[ "$DEVICE" == *"nvme"* ]] || [[ "$DEVICE" == "/dev/sda" ]]; then
    echo "Внимание! Вы указали $DEVICE. Вы уверены, что это флешка, а не системный диск? (y/N)"
    read -r CONFIRM
    if [[ ! "$CONFIRM" =~ ^[Yy]$ ]]; then
        echo "Отменено."
        exit 1
    fi
fi

echo "=== 1. Скачивание прошивки с $REMOTE_USER@$REMOTE_HOST ==="
scp "${REMOTE_USER}@${REMOTE_HOST}:${REMOTE_PATH}" "$LOCAL_TMP"
if [ $? -ne 0 ]; then
    echo "Ошибка: не удалось скачать файл прошивки с Orange Pi."
    exit 1
fi

echo "=== 2. Подготовка и разметка накопителя $DEVICE ==="
sudo umount "${DEVICE}"* 2>/dev/null
sudo wipefs -a "$DEVICE" >/dev/null
echo "start=8192, type=0c" | sudo sfdisk --label dos "$DEVICE" >/dev/null
sudo partprobe "$DEVICE"
sleep 1

echo "=== 3. Форматирование в FAT32 (стандарт Windows SDHC) ==="
sudo mkfs.vfat -F 32 -s 8 -R 32 -h 8192 -g 64/32 "$PARTITION" >/dev/null
if [ $? -ne 0 ]; then
    echo "Ошибка: сбой записи при форматировании $PARTITION. Проверьте контакт флешки."
    rm -f "$LOCAL_TMP"
    exit 1
fi
printf 'MSDOS5.0' | sudo dd of="$PARTITION" bs=1 seek=3 count=8 conv=notrunc status=none

echo "=== 4. Запись firmware.bin на карту ==="
sudo mcopy -i "$PARTITION" "$LOCAL_TMP" ::firmware.bin
sync
rm -f "$LOCAL_TMP"

echo "=== 5. Проверка результата ==="
sudo mdir -i "$PARTITION"
echo "Готово! Извлеките карту, отключите USB от принтера и вставьте карту для прошивки."
