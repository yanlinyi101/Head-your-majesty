@echo off
setlocal
rem SDL reads this before Godot initializes its controller backend.
set "SDL_JOYSTICK_HIDAPI_COMBINE_JOY_CONS=0"
set "SDL_JOYSTICK_HIDAPI_VERTICAL_JOY_CONS=0"
godot --path "%~dp0.." %*
