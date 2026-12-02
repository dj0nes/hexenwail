#include <SDL3/SDL.h>
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>

/* DYLD_INSERT_LIBRARIES fixture. Set CONTROLS_FIXTURE=mouse or pad.
 * SDL focus and capture remain real. Relative mouse polling is replaced
 * with zero except during the synthetic mouse motion window. */
static Uint64 start;
static SDL_Joystick *pad;
static int attached, changed, released, samples;
static void fixture_tick(void)
{

    Uint64 elapsed;

    if (!start) start = SDL_GetTicks();
    elapsed = SDL_GetTicks() - start;
    if (getenv("CONTROLS_FIXTURE") && !strcmp(getenv("CONTROLS_FIXTURE"), "pad")) {
        if (!attached && elapsed > 2000 && SDL_WasInit(SDL_INIT_GAMEPAD)) {
            SDL_VirtualJoystickDesc desc;
            SDL_INIT_INTERFACE(&desc);
            desc.type = SDL_JOYSTICK_TYPE_GAMEPAD;
            desc.naxes = SDL_GAMEPAD_AXIS_COUNT;
            desc.nbuttons = SDL_GAMEPAD_BUTTON_COUNT;
            desc.axis_mask = (1u << SDL_GAMEPAD_AXIS_COUNT) - 1;
            desc.button_mask = (1u << SDL_GAMEPAD_BUTTON_COUNT) - 1;
            desc.name = "Controls fixture";
            SDL_JoystickID id = SDL_AttachVirtualJoystick(&desc);
            if (id) pad = SDL_OpenJoystick(id);
            attached = 1;
            fprintf(stderr, "FIXTURE pad attached=%d error=%s\n", pad != NULL, SDL_GetError());
        }
        if (pad && !changed && elapsed > 7000) {
            SDL_SetJoystickVirtualAxis(pad, SDL_GAMEPAD_AXIS_RIGHTY, 20000);
            SDL_SetJoystickVirtualButton(pad, SDL_GAMEPAD_BUTTON_SOUTH, true);
            changed = 1; fprintf(stderr, "FIXTURE pad axis/button on\n");
        }
        if (pad && changed && !released && elapsed > 8000) {
            SDL_SetJoystickVirtualAxis(pad, SDL_GAMEPAD_AXIS_RIGHTY, 0);
            SDL_SetJoystickVirtualButton(pad, SDL_GAMEPAD_BUTTON_SOUTH, false);
            released = 1; fprintf(stderr, "FIXTURE pad axis/button off\n");
        }
    }
}
static SDL_MouseButtonFlags test_relative(float *x, float *y)
{
    SDL_MouseButtonFlags result = 0;
    fixture_tick();
    if (x) *x = 0;
    if (y) *y = 0;
    if (start && getenv("CONTROLS_FIXTURE") && !strcmp(getenv("CONTROLS_FIXTURE"), "mouse") &&
        x && y && SDL_GetTicks() - start > 7000 && SDL_GetTicks() - start < 7100) {
        *x = 0; *y = 5; ++samples;
        fprintf(stderr, "FIXTURE mouse sample %d dy=5\n", samples);
    }
    return result;
}
#define INTERPOSE(replacement, original) __attribute__((used)) static struct { const void *replacement; const void *original; } _interpose_##original __attribute__((section("__DATA,__interpose"))) = {(const void *)(unsigned long)&replacement, (const void *)(unsigned long)&original}

INTERPOSE(test_relative, SDL_GetRelativeMouseState);
