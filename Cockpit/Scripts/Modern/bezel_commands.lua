-- Semantic controls from the audited native child bridge, never aircraft IDs.
local buttons={[6]='SETUP',[7]='INIT',[8]='BACK',[14]='VSD'} -- Zero-based export indices.
for i=1,5 do buttons[8+i]='L'..i end
for i=1,6 do buttons[14+i]='R'..i end
local M={}
for side=1,2 do
    for index,key in pairs(buttons)do M[52001+(side-1)*30+index]={side=side,key=key}end
end
return M
