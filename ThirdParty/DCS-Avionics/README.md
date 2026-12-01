# DCS-Avionics headers

Source-only declarations from [paweljarosz82/DCS-Avionics](https://github.com/paweljarosz82/DCS-Avionics),
revision `36e373098c6f1caf098697b12eca7b66b50e3dbf`. Retained under GPL-3.0; see
`LICENSE`. Lua headers retain their own embedded copyright/licence notices.

No upstream DLLs or import libraries are included. The build creates a local
adapted header declaring the exported `avDevice` constructor and replacing two
invalid temporary-reference returns with throws, without changing class layout.
Import metadata is generated from a supported, locally installed DCS build.
