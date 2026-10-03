-- Dedicated value codec: preserve array/object shapes and up to 8192-byte strings.
-- Strict local JSON codec. Bounded depth/nodes/strings/bytes; no game API calls.
-- Integer tokens must remain Lua integers with an exact decimal round trip.
local M={}
-- One byte reserved for the output file's terminating newline (512 KiB total).
local limits={bytes=524287,nodes=20000,depth=24,string=8192}
local arrays={properties=true,classes=true,missing=true,customization_arrays=true}
local function finite(n)return n==n and n>-math.huge and n<math.huge end
local function integer(n)return type(n)=='number' and math.type and math.type(n)=='integer' end
function M.decode(raw,max_bytes)
    assert(type(raw)=='string' and #raw<=(max_bytes or limits.bytes),'JSON byte budget exceeded')
    assert(type(math.type)=='function','exact Lua integer arithmetic required')
    local p,n,nodes=1,#raw,0
    local function space()local _,last=raw:find('^[ \t\r\n]*',p);p=(last or p-1)+1 end
    local function quoted()
        assert(raw:sub(p,p)=='"','JSON string required');p=p+1
        local out,count={},0
        while p<=n do
            local c=raw:sub(p,p);p=p+1
            if c=='"' then local s=table.concat(out);assert(#s<=limits.string,'JSON string budget exceeded');return s end
            if c=='\\' then
                local e=raw:sub(p,p);p=p+1
                local map={['"']='"',['\\']='\\',['/']='/',b='\b',f='\f',n='\n',r='\r',t='\t'}
                if e=='u' then
                    local h=raw:sub(p,p+3);assert(#h==4 and h:match('^%x%x%x%x$'),'invalid unicode escape');p=p+4
                    local code=tonumber(h,16)
                    if code>=0xd800 and code<=0xdbff then
                        assert(raw:sub(p,p+1)=='\\u','missing low surrogate');p=p+2
                        local low=raw:sub(p,p+3);assert(#low==4 and low:match('^%x%x%x%x$'),'invalid low surrogate');p=p+4
                        low=tonumber(low,16);assert(low>=0xdc00 and low<=0xdfff,'invalid low surrogate')
                        code=0x10000+(code-0xd800)*0x400+(low-0xdc00)
                    else assert(code<0xdc00 or code>0xdfff,'unpaired low surrogate') end
                    c=utf8.char(code)
                else c=assert(map[e],'invalid JSON escape') end
            else assert(c:byte()>=32,'unescaped JSON control') end
            count=count+#c;assert(count<=limits.string,'JSON string budget exceeded');out[#out+1]=c
        end
        error('unterminated JSON string')
    end
    local parse
    parse=function(depth)
        nodes=nodes+1;assert(nodes<=limits.nodes and depth<=limits.depth,'JSON structure budget exceeded');space()
        local c=raw:sub(p,p)
        if c=='"' then return quoted() end
        if c=='{' then
            p=p+1;space();local out,seen=setmetatable({},{__json_kind="object"}),{}
            if raw:sub(p,p)=='}'then p=p+1;return out end
            while true do
                space();local key=quoted();assert(not seen[key],'duplicate JSON key');seen[key]=true;space()
                assert(raw:sub(p,p)==':','JSON colon required');p=p+1;out[key]=parse(depth+1);space();c=raw:sub(p,p);p=p+1
                if c=='}'then return out end;assert(c==',','JSON object separator required')
            end
        end
        if c=='[' then
            p=p+1;space();local out=setmetatable({},{__json_kind="array"})
            if raw:sub(p,p)==']'then p=p+1;return out end
            while true do
                out[#out+1]=parse(depth+1);space();c=raw:sub(p,p);p=p+1
                if c==']'then return out end;assert(c==',','JSON array separator required')
            end
        end
        for word,value in pairs({['true']=true,['false']=false})do
            if raw:sub(p,p+#word-1)==word then p=p+#word;return value end
        end
        -- Native diagnostic schemas and metadata use no JSON null values.
        assert(raw:sub(p,p+3)~='null','JSON null unsupported in diagnostic contract')
        local begin=p
        if c=='-'then p=p+1 end
        c=raw:sub(p,p);assert(c:match('%d'),'invalid JSON token')
        if c=='0'then p=p+1;assert(not raw:sub(p,p):match('%d'),'leading JSON zero')
        else repeat p=p+1 until not raw:sub(p,p):match('%d') end
        local is_integer=true
        if raw:sub(p,p)=='.'then
            is_integer=false;p=p+1;assert(raw:sub(p,p):match('%d'),'missing fraction digits')
            repeat p=p+1 until not raw:sub(p,p):match('%d')
        end
        if raw:sub(p,p):match('[eE]')then
            is_integer=false;p=p+1;if raw:sub(p,p):match('[+-]')then p=p+1 end
            assert(raw:sub(p,p):match('%d'),'missing exponent digits');repeat p=p+1 until not raw:sub(p,p):match('%d')
        end
        local token=raw:sub(begin,p-1);local value=tonumber(token);assert(value and finite(value),'invalid/nonfinite JSON number')
        if is_integer then assert(integer(value) and tostring(value)==token,'JSON integer precision or canonical form rejected') end
        return value
    end
    local out=parse(0);space();assert(p>n,'trailing JSON data');return out
end
function M.encode(value)
    local out,bytes,nodes,seen={},0,0,{}
    local function append(s)bytes=bytes+#s;assert(bytes<=limits.bytes,'JSON output byte budget exceeded');out[#out+1]=s end
    local function quote(s)
        assert(#s<=8192,'metadata string budget exceeded')
        return '"'..s:gsub('[%z\1-\31\\"]',function(c)
            local map={['"']='\\"',['\\']='\\\\',['\n']='\\n',['\r']='\\r',['\t']='\\t'}
            return map[c] or string.format('\\u%04x',c:byte())
        end)..'"'
    end
    local encode
    encode=function(v,depth,key)
        nodes=nodes+1;assert(nodes<=limits.nodes and depth<=limits.depth,'metadata structure budget exceeded')
        local kind=type(v)
        if kind=='string'then append(quote(v));return end
        if kind=='boolean'then append(tostring(v));return end
        if kind=='number'then assert(finite(v),'nonfinite metadata number');append((v==0 and 1/v==-math.huge) and '-0.0' or (integer(v) and tostring(v) or string.format('%.17g',v)));return end
        assert(kind=='table','unsupported metadata value type');assert(not seen[v],'metadata table cycle');seen[v]=true
        local is_array=(getmetatable(v)or{}).__json_kind=="array" or arrays[key] or v[1]~=nil
        if is_array then
            local size,count=#v,0;for k in pairs(v)do assert(integer(k) and k>=1 and k<=size,'noncontiguous metadata array');count=count+1 end
            assert(count==size,'metadata array hole');append('[')
            for i=1,size do if i>1 then append(',')end;encode(v[i],depth+1,nil)end
            append(']')
        else
            local keys={};for k in pairs(v)do assert(type(k)=='string','metadata object key must be text');keys[#keys+1]=k end
            table.sort(keys);append('{')
            for i,k in ipairs(keys)do if i>1 then append(',')end;append(quote(k));append(':');encode(v[k],depth+1,k)end
            append('}')
        end
        seen[v]=nil
    end
    encode(value,0,nil);return table.concat(out)
end
return M
