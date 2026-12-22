@echo off
cd C:\Users\jsind\Documents\Programming_Stuff\flutter\karnisiento
echo Cleaning build...
rmdir /s /q build
rmdir /s /q .dart_tool
flutter clean
echo Getting dependencies...
flutter pub get
echo Building debug...
flutter build debug
echo Build complete!
pause