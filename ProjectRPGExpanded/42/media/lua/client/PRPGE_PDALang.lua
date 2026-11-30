-- v0.10.48: PDA language (Settings tab, < >). Changes only this mod's texts
if not PRPGE_Wrap then require '00_PRPGE_0Builtins' end
-- (UI_PRPGE_* and UI_RPG_* keys: PDA, HUD card, Mystery Box, world danger...);
-- the rest of the game keeps the game language. The chosen language file is
-- read once from the mod folder; missing keys fall back to English.
local M={}
-- Languages whose letters the game's default fonts draw. Chinese, Japanese,
-- Korean, Thai and Arabic need the game's own font set: use them as game language.
-- 1.0.1: Chinese (cjk=true) can be chosen in any game language; its characters are drawn only with the game's
-- Chinese fonts, which the game loads when its own language is Chinese (CN or CH).
-- 1.0.2: Ukrainian (default fonts) and Korean (cjk=true: drawn only with the game's Korean fonts, game language KO).
-- 1.0.10: Japanese (cjk=true: drawn only with the game's Japanese fonts, game language JP) and Turkish (default fonts).
-- v0.10.49: names are read from UI_PRPGE_LangName_<code> (native spelling, UTF-8
-- Translate files); the ASCII names here are only a fallback.
M.LANGS={
 {code=nil,name=nil},
 {code='EN',name='English'},{code='ES',name='Espanol'},{code='FR',name='Francais'},{code='DE',name='Deutsch'},
 {code='IT',name='Italiano'},{code='PT',name='Portugues'},{code='PTBR',name='Portugues (Brasil)'},{code='RU',name='Russkiy'},
 {code='CN',name='Zhongwen',cjk=true},
 {code='UA',name='Ukrainska'},
 {code='KO',name='Hangugeo',cjk=true},
 {code='JP',name='Nihongo',cjk=true},
 {code='TR',name='Turkce'},
}
-- v0.10.59: only the fully translated languages (a saved choice beyond them = game language).
local MOD='ProjectRPGExpanded'
local tables={}
local active,english=nil,nil
M.index=1
-- Kahlua strings are Java strings: string.char(cp) is one character for any code
-- point. Desktop Lua 5.1 (tests) has byte strings: build the UTF-8 bytes there.
local WIDE=pcall(string.char,256)
local function utf8(cp)
 if WIDE then return string.char(cp) end
 if cp<0x80 then return string.char(cp) elseif cp<0x800 then return string.char(0xC0+math.floor(cp/64),0x80+cp%64)
 else return string.char(0xE0+math.floor(cp/4096),0x80+math.floor(cp/64)%64,0x80+cp%64) end
end
M.utf8=utf8
-- Flat {"key": "value"} JSON (the Translate files).
function M.Parse(text)
 local t={};local i=1;local n=#text
 local function str()
  local out={};i=i+1
  while i<=n do
   local j=text:find('["\\]',i);if not j then i=n+1;break end
   out[#out+1]=text:sub(i,j-1);local c=text:sub(j,j)
   if c=='"' then i=j+1;return table.concat(out) end
   local e=text:sub(j+1,j+1)
   if e=='n' then out[#out+1]='\n';i=j+2 elseif e=='t' then out[#out+1]='\t';i=j+2
   elseif e=='u' then out[#out+1]=utf8(tonumber(text:sub(j+2,j+5),16) or 63);i=j+6
   else out[#out+1]=e;i=j+2 end
  end
  return table.concat(out)
 end
 while true do
  local s=text:find('"',i,true);if not s then break end;i=s;local k=str()
  local c=text:find(':',i,true);if not c then break end;i=c+1
  local q=text:find('"',i,true);if not q then break end;i=q;t[k]=str()
 end
 return t
end
-- v0.10.50: UI.json (PDA, HUD, box, danger...) and Tooltip.json (node titles and
-- descriptions) of the chosen language.
local function readFile(code,file)
 local ok,t=pcall(function()
  local r=getModFileReader and getModFileReader(MOD,'media/lua/shared/Translate/'..code..'/'..file,false)
  if not r then return nil end
  local lines={};local ln=r:readLine()
  while ln do lines[#lines+1]=ln;ln=r:readLine() end
  r:close()
  local text=table.concat(lines,'\n')
  if text:sub(1,3)=='\239\187\191' then text=text:sub(4) elseif text:byte(1)==65279 then text=text:sub(2) end
  return M.Parse(text)
 end)
 return ok and t or nil
end
function M.Load(code)
 if not code then return nil end
 if tables[code]~=nil then return tables[code] or nil end
 local ui=readFile(code,'UI.json')
 if ui then
  local tips=readFile(code,'Tooltip.json')
  if tips then for k,v in pairs(tips) do if ui[k]==nil then ui[k]=v end end end
 elseif print then print('[PDA Lang] could not read the '..tostring(code)..' texts') end
 tables[code]=ui or false
 return ui
end
-- Java Translator behaviour: %1..%9 are the call arguments, then %% becomes %.
local function format(v,...)
 local args={...}
 if #args>0 then v=v:gsub('%%(%d)',function(d) local a=args[tonumber(d)];if a~=nil then return tostring(a) end end) end
 return (v:gsub('%%%%','%%'))
end
local original=getText
M.original=original
local function ours(key) return type(key)=='string' and (key:sub(1,9)=='UI_PRPGE_' or key:sub(1,7)=='UI_RPG_' or key:sub(1,21)=='Tooltip_RPGSkillTree_') end
-- v0.10.51: the game's getText only fills %1..%9; author texts use %s/%d
-- ("CONTINUE DRAW (x%s)"), so those are filled here with the same values.
local function fill(v,...)
 if select('#',...)>0 and type(v)=='string' and v:find('%%[sd]') then
  local ok,s=pcall(string.format,v,...);if ok then return s end
 end
 return v
end
-- Survivor PDA 1.0.4: our texts asked without arguments are kept once read (the HUD asked for the same ones every
-- frame, each a Java lookup); the store restarts when the PDA language changes (M.Set raises M.revision).
local function lookup(key,...)
 if ours(key) then
  if active then
   local v=active[key] or english and english[key]
   if v then return fill(format(v,...),...) end
  end
  return fill(original(key,...),...)
 end
 return original(key,...)
end
local kept,keptRev={},nil
getText=function(key,...)
 if select('#',...)>0 then return lookup(key,...) end
 if keptRev~=M.revision then kept={};keptRev=M.revision end
 local v=kept[key];if v~=nil then return v end
 v=lookup(key)
 if v~=key and ours(key) then kept[key]=v end
 return v
end
M.revision=0
function M.Set(index)
 index=math.floor(tonumber(index) or 1);if index<1 or index>#M.LANGS then index=1 end
 M.index=index;local code=M.LANGS[index].code;M.revision=M.revision+1
 if not code then active,english=nil,nil;return index end
 active=M.Load(code);english=code~='EN' and M.Load('EN') or nil
 if not active then M.index=1;english=nil end
 return M.index
end
function M.Name(index)
 local l=M.LANGS[index or M.index]
 if l and l.code then
  local key='UI_PRPGE_LangName_'..l.code
  local ok,s=pcall(original,key)
  if ok and type(s)=='string' and s~=key and s~='' then return s end
  local en=M.Load('EN');if en and en[key] then return en[key] end
 end
 if l and l.name then return l.name end
 local ok,s=pcall(original,'UI_PRPGE_SetLangGame');return ok and s~='UI_PRPGE_SetLangGame' and s or 'Game language'
end
-- Both directions; a language whose file cannot be read is skipped.
function M.Step(dir)
 dir=(dir or 1)<0 and -1 or 1
 local n=#M.LANGS;local i=M.index
 for _=1,n do
  i=PRPGE_Wrap(i+dir,n)
  if not M.LANGS[i].code or M.Load(M.LANGS[i].code) then break end
 end
 i=M.Set(i);local ok,PDA=pcall(require,'PRPGE_PDA');if ok and PDA.SetPref then PDA.SetPref('lang',i) end
 return i
end
-- Saved choice (PDA layout file), applied once the game has started.
function M.Restore()
 local ok,PDA=pcall(require,'PRPGE_PDA')
 if ok and PDA.Pref then M.Set(PDA.Pref('lang') or 1) end
end
if Events and Events.OnGameStart then Events.OnGameStart.Add(M.Restore) end
return M
