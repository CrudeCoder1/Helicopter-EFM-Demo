# DCS compatibility

The current native component bundle admits **DCS 2.9.32.30490 only**. No other
DCS build is admitted by this refactoring. Component checks refuse an unsupported
host; changing a version label or bypassing those checks is not a supported
update procedure.

| Component | Aircraft-facing responsibility |
| --- | --- |
| `AH6L.dll` | Aircraft flight model; requires normal simulator flight testing. |
| `RadioOps.dll` | Radio/intercom operations. |
| `StockADF.dll` | Received-bearing ADF. |
| `TGP.dll` | MFD camera and laser services. |

Keep the supplied DLLs, Lua scripts and models together. A DCS update may require
a new component bundle and a complete aircraft regression test. Missing services
do not establish that the rest of the aircraft is fully usable; universal graceful
degradation is not claimed.

The aircraft repository consumes verified bundles. Component implementation,
build and compatibility-maintenance instructions belong with their corresponding
source, not in the aircraft integration guide. See the [build instructions](../README.md#build-the-project-from-source-developers)
and [trial workflow](TrialWorkflow.md) for bundle use and source delivery.

Successful compilation and offline checks do not prove startup, flight,
rendering, radio/audio, ADF, laser lifetime, hardware, VR or multiplayer acceptance.
Test the exact deployed candidate and record the user's actual observations
before delivery; see [TrialWorkflow.md](TrialWorkflow.md).
