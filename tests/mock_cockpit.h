// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include "FlightModel/stdafx.h"
#include <map>
#include <string>
#include <cstring>
#include <stdexcept>

// One shared mock API for all actual-source test translation units. Stable map
// nodes keep parameter handles valid; never clear the map between aircrafts.
// No CockpitBase.dll is inspected, loaded or called by these tests.
namespace MockCockpit {
inline std::map<std::string, double> parameters;
inline std::map<int, float> drawings;
inline void* param(const char* name) { return &parameters[name]; }
inline void number(void* handle, double value) { *static_cast<double*>(handle) = value; }
inline bool readNumber(const void* handle, double& value, bool) { value = *static_cast<const double*>(handle); return true; }
inline void text(void*, const char*) {}
inline bool readText(const void*, char* buffer, unsigned size) { if (size) buffer[0] = 0; return true; }
inline int compare(void* a, void* b) { return a == b ? 0 : 1; }
inline void dispatch(int, int, double) {}
inline void setDraw(int arg, float value) { drawings[arg] = value; }
inline float getDraw(int arg) { return drawings[arg]; }
inline HMODULE module(const char*) { return reinterpret_cast<HMODULE>(1); }
inline FARPROC proc(HMODULE, const char* name) {
#define MOCK(symbol, function) if (std::strcmp(name, symbol) == 0) return reinterpret_cast<FARPROC>(&function)
    MOCK("ed_cockpit_get_parameter_handle", param);
    MOCK("ed_cockpit_update_parameter_with_number", number);
    MOCK("ed_cockpit_parameter_value_to_number", readNumber);
    MOCK("ed_cockpit_update_parameter_with_string", text);
    MOCK("ed_cockpit_parameter_value_to_string", readText);
    MOCK("ed_cockpit_compare_parameters", compare);
    MOCK("ed_cockpit_dispatch_action_to_device", dispatch);
    MOCK("ed_cockpit_set_draw_argument", setDraw);
    MOCK("ed_cockpit_get_draw_argument", getDraw);
    MOCK("ed_cockpit_set_external_draw_argument", setDraw);
    MOCK("ed_cockpit_get_external_draw_argument", getDraw);
#undef MOCK
    throw std::runtime_error(std::string("Unexpected cockpit API in offline test: ") + name);
}
}
