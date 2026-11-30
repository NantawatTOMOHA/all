-- 1.0.1: the pieces of a text for line wrapping. Chinese has no spaces between words, so every Chinese character
-- is a place where a line may break; anything else breaks only at spaces, as before.
-- Split(s) returns two lists: ws[i] is the i-th piece, js[i] is the same piece as it is appended to the line before it
-- (' '..piece where the text had a space, the piece alone where it had none). A line is ws[first]..js[2]..js[3]...
-- Closing punctuation never starts a line (it stays on the piece before it); opening brackets and quotes never end one.
local W={}
-- Kahlua strings are Java strings (one character per index); desktop Lua 5.1 (the tests) has UTF-8 bytes.
local WIDE=pcall(string.char,256)
local CLOSE,OPEN={},{}
for _,cp in ipairs({0x3001,0x3002,0xFF0C,0xFF0E,0xFF01,0xFF1F,0xFF1B,0xFF1A,0xFF09,0xFF3D,0xFF5D,0x3009,0x300B,0x300D,0x300F,
 0x3011,0x3015,0x3017,0x201D,0x2019,0x2026,0x2014,0xFF5E,0x30FB,0x00B7}) do CLOSE[cp]=true end
-- 1.0.10: Japanese small kana and the long vowel mark stay with the character before them
for _,cp in ipairs({0x3041,0x3043,0x3045,0x3047,0x3049,0x3063,0x3083,0x3085,0x3087,0x308E,0x30A1,0x30A3,0x30A5,0x30A7,
 0x30A9,0x30C3,0x30E3,0x30E5,0x30E7,0x30EE,0x30F5,0x30F6,0x30FC,0x3005,0x309D,0x309E,0x30FD,0x30FE}) do CLOSE[cp]=true end
for _,cp in ipairs({0xFF08,0xFF3B,0xFF5B,0x3008,0x300A,0x300C,0x300E,0x3010,0x3014,0x3016,0x201C,0x2018}) do OPEN[cp]=true end
local function cjk(cp)
 return (cp>=0x2E80 and cp<=0x9FFF) or (cp>=0xF900 and cp<=0xFAFF) or (cp>=0xFE30 and cp<=0xFE4F) or (cp>=0xFF00 and cp<=0xFFEF)
  or CLOSE[cp]==true or OPEN[cp]==true
end
W.IsCJK=cjk
-- one character at i: its text, its code point and the index after it
local function char(s,i)
 local b=s:byte(i)
 if WIDE or b<0xC0 then return s:sub(i,i),b,i+1 end
 local c1=(s:byte(i+1) or 128)-128
 if b<0xE0 then return s:sub(i,i+1),(b-0xC0)*64+c1,i+2 end
 local c2=(s:byte(i+2) or 128)-128
 if b<0xF0 then return s:sub(i,i+2),(b-0xE0)*4096+c1*64+c2,i+3 end
 return s:sub(i,i+3),0x10000,i+4
end
local function blank(cp) return cp==32 or cp==9 or cp==10 or cp==13 end
local cache,count={},0
local function split(s)
 local ws,js={},{}
 local i,n=1,#s
 local cur,curSp=nil,false               -- the piece being built, whether a space came before it
 local space=false
 local glueNext=false                       -- the last piece was an opening bracket: the next piece joins it
 local function push()
  if cur then
   if glueNext and #ws>0 then ws[#ws]=ws[#ws]..(curSp and ' ' or '')..cur;js[#js]=js[#js]..(curSp and ' ' or '')..cur
   else ws[#ws+1]=cur;js[#js+1]=(curSp and ' ' or '')..cur end
   glueNext=false
  end
  cur=nil
 end
 while i<=n do
  local ch,cp,nx=char(s,i)
  if blank(cp) then push();space=true
  elseif cjk(cp) then
   push()
   if CLOSE[cp] and #ws>0 and not space then ws[#ws]=ws[#ws]..ch;js[#js]=js[#js]..ch
   else cur,curSp=ch,space;push();if OPEN[cp] then glueNext=true end end
   space=false
  else
   if cur==nil then cur,curSp=ch,space else cur=cur..ch end
   space=false
  end
  i=nx
 end
 push()
 if #js>0 then js[1]=ws[1] end
 return ws,js
end
function W.Split(s)
 s=tostring(s or '')
 local c=cache[s]
 if c then return c[1],c[2] end
 local ws,js=split(s)
 count=count+1;if count>600 then cache,count={},0 end
 cache[s]={ws,js}
 return ws,js
end
-- pieces a..b as one line
function W.Concat(ws,js,a,b)
 local out={ws[a]}
 for k=a+1,b do out[#out+1]=js[k] end
 return table.concat(out)
end
return W
