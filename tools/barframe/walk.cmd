@echo off
rem The standalone winter bar. Workshop assets are read in place. No game or DEV session.
setlocal
cd /d "%~dp0..\.."
set "JDK=%USERPROFILE%\Zomboid\tools\jdk-25\bin"
set "GAME=C:\Program Files (x86)\Steam\steamapps\common\ProjectZomboid"
set "MODJAR=42\media\java\client\KnoxInventoryJava.jar"
if not exist "%MODJAR%" (
    echo Build the Knox jar first: java\build.ps1
    pause
    exit /b 1
)
rem Compile the viewer and the menu's inspection bridge into the same class loader.
set "OUT=java\build\barframe-viewer"
"%JDK%\javac.exe" --release 17 -encoding UTF-8 -cp "%MODJAR%;%GAME%\projectzomboid.jar" -d "%OUT%" tools\barframe\BarInspection.java tools\barframe\BarOverlay.java tools\barframe\Harness.java
if errorlevel 1 exit /b 1
start "Knox" "%JDK%\javaw.exe" --enable-native-access=ALL-UNNAMED --sun-misc-unsafe-memory-access=allow -Dfile.encoding=UTF-8 -Djava.awt.headless=true -cp "%OUT%;%MODJAR%;%GAME%\projectzomboid.jar" Harness --walk
