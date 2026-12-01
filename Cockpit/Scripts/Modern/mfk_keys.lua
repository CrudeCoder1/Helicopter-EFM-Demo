-- Single registry for authoring, connector identities, mouse input and tests.
-- Alphabetic military-keypad rows; numeric pad and functions stay to the right.
-- Preserve all first-prototype command/argument IDs despite the layout change.
local keys={}
local identities={}
local original={}
for letter in('QWERTYUIOPASDFGHJKLZXCVBNM'):gmatch('.')do original[#original+1]=letter end
for _,id in ipairs({'SPC','7','8','9','4','5','6','1','2','3','MINUS','0','DOT','CLR','DEL','RTN','LEFT','RIGHT'})do
    original[#original+1]=id
end
for i,id in ipairs(original)do identities[id]=i-1 end
local function key(id,label,x,y,w,h)
    local i=assert(identities[id])
    keys[#keys+1]={id=id,label=label,x=x,y=y,w=w or .0145,h=h or .0145,
        argument=1100+i,press=51001+i,release=51101+i,connector='AH6LK_PNT_'..id}
end
for r,letters in ipairs({'ABCDEFG','HIJKLMN','OPQRSTU'})do
    for c=1,#letters do
        local letter=letters:sub(c,c)
        key(letter,letter,-.121+(c-1)*.020,.0315-(r-1)*.021)
    end
end
for c,id in ipairs({'LEFT','V','W','X','Y','Z','RIGHT'})do
    key(id,id=='LEFT'and'<'or id=='RIGHT'and'>'or id,-.121+(c-1)*.020,-.0315)
end
for r,row in ipairs({{'7','8','9'},{'4','5','6'},{'1','2','3'},{'MINUS','0','DOT'}})do
    for c,id in ipairs(row)do
        key(id,id=='MINUS'and'-'or id=='DOT'and'.'or id,.042+(c-1)*.019,.0315-(r-1)*.021)
    end
end
for r,id in ipairs({'CLR','DEL','SPC','RTN'})do key(id,id,.116,.0315-(r-1)*.021,.024,.0145)end
return keys
