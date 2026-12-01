local DbOption  = require('Options.DbOption')
local i18n	    = require('i18n')

local _ = i18n.ptranslate

return {
	enableClipboard = DbOption.new():setValue(false):checkbox(),
	trimMode = DbOption.new():setValue(0):combo({
		DbOption.Item(_('Instant Trim')):Value(0),
		DbOption.Item(_('FFB-friendly Trim')):Value(1),
	}),
	trimPedals = DbOption.new():setValue(false):checkbox(),
	ffbRotorVibration = DbOption.new():setValue(0):combo({
		DbOption.Item(_('Off')):Value(0),
		DbOption.Item(_('Gentle (20%)')):Value(20),
		DbOption.Item(_('Medium (40%)')):Value(40),
		DbOption.Item(_('Strong (60%)')):Value(60),
		DbOption.Item(_('Full base (100%)')):Value(100),
	}),
	ffbRotorFrequencyMultiplier = DbOption.new():setValue(5.0):editbox(),
	ffbRotorIntensityMultiplier = DbOption.new():setValue(1.0):editbox(),
	buffetCameraShake = DbOption.new():setValue(50):slider(DbOption.Range(0, 100)),

	aimingMarkRemove	= DbOption.new():setValue(false):checkbox(),
	aimingMarkOption	= DbOption.new():setValue(3):combo({DbOption.Item(_('AH6L_NONE')):Value(0),
															DbOption.Item(_('DOT')):Value(1),
															DbOption.Item(_('X')):Value(2),
															DbOption.Item(_('+')):Value(3),
															DbOption.Item(_('CIRCLE')):Value(4),
															}),
}
