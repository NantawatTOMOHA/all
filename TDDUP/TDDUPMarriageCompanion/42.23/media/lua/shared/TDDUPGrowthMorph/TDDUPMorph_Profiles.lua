-- TDDUPGrowthMorph canonical annual child-growth profiles.
-- Frozen from the existing WolfBond age3-age18 table.
-- M2.3 applies age-driven HF67C finalScale height and canonical age-driven bone proportions.

local P = {
    ADULT_HEIGHT_METERS = 1.7000,
    order = { "age3", "age4", "age5", "age6", "age7", "age8", "age9", "age10", "age11", "age12", "age13", "age14", "age15", "age16", "age17", "age18" },
    stages = {
        age3  = { id="age3",  label="Age 3",  approxAgeYears=3,  heightMeters=0.9500, pelvisIdx=2, scales={1.2000,0.7000,0.6000,0.6000,0.6000,0.6000,0.6500,0.6500,0.6500,0.6500} },
        age4  = { id="age4",  label="Age 4",  approxAgeYears=4,  heightMeters=1.0167, pelvisIdx=2, scales={1.1667,0.7333,0.6267,0.6267,0.6400,0.6400,0.6733,0.6733,0.6867,0.6867} },
        age5  = { id="age5",  label="Age 5",  approxAgeYears=5,  heightMeters=1.0833, pelvisIdx=2, scales={1.1333,0.7667,0.6533,0.6533,0.6800,0.6800,0.6967,0.6967,0.7233,0.7233} },
        age6  = { id="age6",  label="Age 6",  approxAgeYears=6,  heightMeters=1.1500, pelvisIdx=2, scales={1.1000,0.8000,0.6800,0.6800,0.7200,0.7200,0.7200,0.7200,0.7600,0.7600} },
        age7  = { id="age7",  label="Age 7",  approxAgeYears=7,  heightMeters=1.2050, pelvisIdx=2, scales={1.0933,0.8133,0.7033,0.7033,0.7433,0.7433,0.7500,0.7500,0.7900,0.7900} },
        age8  = { id="age8",  label="Age 8",  approxAgeYears=8,  heightMeters=1.2600, pelvisIdx=2, scales={1.0867,0.8267,0.7267,0.7267,0.7667,0.7667,0.7800,0.7800,0.8200,0.8200} },
        age9  = { id="age9",  label="Age 9",  approxAgeYears=9,  heightMeters=1.3150, pelvisIdx=2, scales={1.0800,0.8400,0.7500,0.7500,0.7900,0.7900,0.8100,0.8100,0.8500,0.8500} },
        age10 = { id="age10", label="Age 10", approxAgeYears=10, heightMeters=1.3700, pelvisIdx=2, scales={1.0733,0.8533,0.7733,0.7733,0.8133,0.8133,0.8400,0.8400,0.8800,0.8800} },
        age11 = { id="age11", label="Age 11", approxAgeYears=11, heightMeters=1.4250, pelvisIdx=2, scales={1.0667,0.8667,0.7967,0.7967,0.8367,0.8367,0.8700,0.8700,0.9100,0.9100} },
        age12 = { id="age12", label="Age 12", approxAgeYears=12, heightMeters=1.4800, pelvisIdx=2, scales={1.0600,0.8800,0.8200,0.8200,0.8600,0.8600,0.9000,0.9000,0.9400,0.9400} },
        age13 = { id="age13", label="Age 13", approxAgeYears=13, heightMeters=1.5167, pelvisIdx=2, scales={1.0500,0.9000,0.8500,0.8500,0.8833,0.8833,0.9167,0.9167,0.9500,0.9500} },
        age14 = { id="age14", label="Age 14", approxAgeYears=14, heightMeters=1.5533, pelvisIdx=2, scales={1.0400,0.9200,0.8800,0.8800,0.9067,0.9067,0.9333,0.9333,0.9600,0.9600} },
        age15 = { id="age15", label="Age 15", approxAgeYears=15, heightMeters=1.5900, pelvisIdx=3, scales={1.0300,0.9400,0.9100,0.9100,0.9300,0.9300,0.9500,0.9500,0.9700,0.9700} },
        age16 = { id="age16", label="Age 16", approxAgeYears=16, heightMeters=1.6267, pelvisIdx=3, scales={1.0200,0.9600,0.9400,0.9400,0.9533,0.9533,0.9667,0.9667,0.9800,0.9800} },
        age17 = { id="age17", label="Age 17", approxAgeYears=17, heightMeters=1.6633, pelvisIdx=3, scales={1.0100,0.9800,0.9700,0.9700,0.9767,0.9767,0.9833,0.9833,0.9900,0.9900} },
        age18 = { id="age18", label="Age 18", approxAgeYears=18, heightMeters=1.7000, pelvisIdx=3, scales={1.0000,1.0000,1.0000,1.0000,1.0000,1.0000,1.0000,1.0000,1.0000,1.0000} },
    }
}

function P.GetByAge(age)
    age = math.max(3, math.min(18, math.floor(tonumber(age) or 3)))
    return P.stages["age" .. tostring(age)]
end

function P.Get(profileId)
    return P.stages[tostring(profileId or "")]
end

return P
