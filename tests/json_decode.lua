-- Small JSON decoder for save round-trip tests; sibling of json_encode.lua.
-- Covers exactly what the encoder emits: objects, arrays, strings (with
-- escapes), numbers, booleans, null. Test-only, never production data.
local function decode(s)
 assert(type(s)=='string','decode expects a string')
 local pos=1
 local function err() error('bad JSON at byte '..pos) end
 local function skip() local _,e=s:find('^%s*',pos);pos=(e or pos-1)+1 end
 local str,val
 function str()
  -- pos is at the opening quote
  local parts={}
  pos=pos+1
  while true do
   local c=s:sub(pos,pos)
   if c=='' then err() end
   if c=='"' then pos=pos+1;return table.concat(parts) end
   if c=='\\' then
    local n=s:sub(pos+1,pos+1)
    if n=='u' then
     local cp=tonumber(s:sub(pos+2,pos+5),16) or 0
     parts[#parts+1]=cp<128 and string.char(cp) or '?'
     pos=pos+6
    else
     parts[#parts+1]=({['"']='"',['\\']='\\',['/']='/',b='\b',f='\f',n='\n',r='\r',t='\t'})[n] or n
     pos=pos+2
    end
   else parts[#parts+1]=c;pos=pos+1 end
  end
 end
 local function num()
  local tok=s:match('^%-?%d+%.?%d*[eE]?[%-%+]?%d*',pos)
  local n=tok and tonumber(tok)
  if not n then err() end
  pos=pos+#tok
  return n
 end
 function val()
  skip()
  local c=s:sub(pos,pos)
  if c=='{' then
   pos=pos+1
   local t={}
   skip()
   if s:sub(pos,pos)=='}' then pos=pos+1;return t end
   while true do
    skip()
    if s:sub(pos,pos)~='"' then err() end
    local k=str()
    skip()
    if s:sub(pos,pos)~=':' then err() end
    pos=pos+1
    t[k]=val()
    skip()
    c=s:sub(pos,pos)
    if c==',' then pos=pos+1
    elseif c=='}' then pos=pos+1;return t
    else err() end
   end
  elseif c=='[' then
   pos=pos+1
   local t={}
   skip()
   if s:sub(pos,pos)==']' then pos=pos+1;return t end
   while true do
    t[#t+1]=val()
    skip()
    c=s:sub(pos,pos)
    if c==',' then pos=pos+1
    elseif c==']' then pos=pos+1;return t
    else err() end
   end
  elseif c=='"' then return str()
  elseif s:sub(pos,pos+3)=='true' then pos=pos+4;return true
  elseif s:sub(pos,pos+4)=='false' then pos=pos+5;return false
  elseif s:sub(pos,pos+3)=='null' then pos=pos+4;return nil
  end
  return num()
 end
 local out=val()
 skip()
 return out
end
return decode
