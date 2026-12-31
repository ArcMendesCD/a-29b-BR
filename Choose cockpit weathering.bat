@echo off
rem Copies one weathering level over the default cockpit textures. Close DCS first.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Weathering\choose.ps1" %*
pause
