@echo off
rem Boot PC-V from the ISO with a persistent data disk.
rem usage: run-qemu.bat pcv.iso pcv-data.img
if "%~1"=="" (echo usage: run-qemu.bat pcv.iso pcv-data.img & exit /b 1)
set DATA=%~2
if "%DATA%"=="" set DATA=pcv-data.img
qemu-system-x86_64 -m 128 -cdrom "%~1" -boot d -drive file="%DATA%",format=raw,if=ide,index=1
