-- AH-6L-owned presentation dimensions; existing ARGUS bitmap font unchanged.
-- Sizes are fractions of HALF screen width, not physical font points. Large
-- values, smaller units and roomy header/footer bands form the new hierarchy.
local M={FOOTER_COLUMNS=8}
function M.layout(width,height)
    local function font(h,w)return {width*h,width*w,0,0}end
    local l={readoutFont=font(.214,.150),headingFont=font(.214,.150),
        unitFont=font(.138,.1035),captionFont=font(.110,.0825),autoFont=font(.110,.075),
        timeFont=font(.199,.110),secondsFont=font(.153,.075),timeLabelFont=font(.095,.060),
        mapFont=font(.110,.080),compassFont=font(.168,.126),
        footerFont=font(.184,.112),panelFont=font(.095,.085)}
    l.topRow=height-width*.127
    l.bottomRow=l.topRow-width*.239
    l.headingLabel=height-width*.075
    l.headerBottom=math.min(height*.70,l.bottomRow-width*.127)
    l.footerBottomRow=-height+width*.112
    l.footerTopRow=l.footerBottomRow+width*.209
    l.footerTop=math.max(-height*.76,l.footerTopRow+width*.112)
    l.mapTop=l.headerBottom-width*.015
    l.mapBottom=l.footerTop+width*.015
    -- Fill the chart's full height, not the smaller gap between captions.
    -- Translate the DEP graphics together to the chart midpoint. Only half a
    -- tick's stroke is inset; unusually tall canvases are limited by width.
    l.depCenterY=(l.mapTop+l.mapBottom)/2
    l.depRadius=math.min(width*.96,(l.mapTop-l.mapBottom)/2)-width*.004
    -- Keep upright numerals inside the caption rows, rather than making the
    -- whole rose smaller to accommodate those rows.
    l.depLabelRadius=math.min(l.depRadius*(.74/.94),(l.mapTop-l.mapBottom)/2-width*.24)
    local depFontScale=math.min(1,l.depLabelRadius/(width*.43))
    l.depCompassFont={l.compassFont[1]*depFontScale,l.compassFont[2]*depFontScale,0,0}
    l.panelStep=(l.mapTop-l.mapBottom-width*.04)/14
    l.panelTop=l.mapTop-width*.02-l.panelStep/2
    l.panelFont[1]=math.min(l.panelFont[1],l.panelStep)
    l.cdiBottom=l.footerBottomRow+width*.075
    l.cdiTop=l.footerBottomRow+width*.200
    return l
end
return M
