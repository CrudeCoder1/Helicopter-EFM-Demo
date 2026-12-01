
Common_origin          		= CreateElement "ceSimple"
Common_origin.name			= "Common_origin"
Common_origin.element_params = {"TNL3100_Power"}
Common_origin.controllers 	= {{"parameter_in_range",0,.5,1.5}}
Add(Common_origin)


-- Reserve a safe string fallback before the backend is ready/stale. The native
-- text controller must never receive a numeric-only string/default numeric param.
local live=CreateElement 'ceSimple'
live.name='Trimble_live';live.parent_element=Common_origin.name
live.element_params={'TNL3100_Ready'};live.controllers={{'parameter_in_range',0,.5,1.5}}
Add(live)
local size={GetHalfWidth()*2/20/0.65,GetHalfWidth()*2/20,0,0}
addText('topRow',live.name,{-GetHalfWidth(),vertPos(45)},{'%s'},{'TNL3100_Line1'},{{'text_using_parameter',0,0}},nil,'LeftCenter',size)
addText('botRow',live.name,{-GetHalfWidth(),vertPos(-35)},{'%s'},{'TNL3100_Line2'},{{'text_using_parameter',0,0}},nil,'LeftCenter',size)
local wait=CreateElement 'ceSimple'
wait.name='Trimble_wait';wait.parent_element=Common_origin.name
wait.element_params={'TNL3100_Ready'};wait.controllers={{'parameter_in_range',0,-.5,.5}}
Add(wait)
addText('Trimble_wait_text',wait.name,{0,0},nil,nil,nil,nil,nil,size,'RECEIVER LINK WAIT')
