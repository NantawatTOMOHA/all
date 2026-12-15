local CONFIG =
{
  ITEM_TAG          = "NVITEM",

  CHARGE_DRAIN_RATE = 0.0005,
  CHARGE_MAX        = 1,

  PARAM_VISCONE_INTENSITY  = 3,
  PARAM_VISCONE_RANGE      = 50,
  PARAM_OVERLAY_BRIGHTNESS = 0.2,
  PARAM_FILTER = {
    { getText("UI_NV_NOISELESS")   , getTexture("media/textures/overlay-noiseless.png")  },
    { getText("UI_NV_LINEAR_BLUR") , getTexture("media/textures/overlay-linearblur.png") },
    { getText("UI_NV_INFRARED")    , getTexture("media/textures/overlay-infrared.png")   },
	{ getText("UI_NV_THERMAL")     , getTexture("media/textures/overlay-thermal.png")    },
	{ getText("UI_NV_DIGITAL")     , getTexture("media/textures/overlay-digital.png")    },
	{ getText("UI_NV_STEALTH")     , getTexture("media/textures/overlay-stealth.png")    },
	{ getText("UI_NV_RETRO")       , getTexture("media/textures/overlay-retro.png")      }
  },

  PARAM_BRIGHTNESS = {
    Min = 0.1,
	Low = 0.2,
    Med = 0.3,
	Hi  = 0.4,
	Max = 0.5,
    Ult = 0.6
  },

  REPAIR_RECIPES = {
    {
      PERKS     = { Electricity = 4      },
      MATERIALS = { ElectronicsScrap = 2 },
      CHANCE    = function( level ) return 10 - level end,
      RESTORE   = function( level ) return 100        end
    }
  }

}

return CONFIG
