-- Derived from approved saved model; tilt is baked into the EDM.
-- Metres, cockpit reference. The EDM screen is 1.6 mm aft of this origin.
-- Must match the generated TGP/layout.lua in this isolated integration payload.
-- Native-reviewed reverse-plate trial: same fore/aft pose, +10 mm outboard.
-- Keep height, attitude, physical model size and the pilot viewpoint unchanged.
-- Tune x/y/z here: metres; +X nose, +Y up, +Z aircraft right.
-- The video layout reads this same file. Keep angles at zero for this mounting.
return {["x"]=0.75,["y"]=-0.4,["z"]=0.32,["yaw"]=0,["pitch"]=0,["roll"]=0}
