local placement=dofile(LockOn_Options.script_path..'MFDL/placement.lua')
return placement.shared(placement.indicator('PILOT'),placement.indicator('COPILOT'))
