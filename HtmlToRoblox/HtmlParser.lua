-----------------------------------------------------------
-- Services
-----------------------------------------------------------
local HtmlParser = {}

-----------------------------------------------------------
-- Variables
-----------------------------------------------------------
local TokenType = {
    DOCTYPE = "DOCTYPE",
    START_TAG = "START_TAG",
    END_TAG = "END_TAG",
    COMMENT = "COMMENT",
    CHARACTER = "CHARACTER",
    END_OF_FILE = "END_OF_FILE"
}

local TagDefinitions = require("./HtmlTagDefinitions")
local VOID_ELEMENTS = TagDefinitions.getVoidElementSet()

local HTML_ENTITIES = {
    ["&amp;"] = "&",
    ["&lt;"] = "<",
    ["&gt;"] = ">",
    ["&quot;"] = "\"",
    ["&apos;"] = "'",
    ["&nbsp;"] = " ",
    ["&copy;"] = "©",
    ["&reg;"] = "®",
    ["&trade;"] = "™",
    ["&hellip;"] = "…",
    ["&mdash;"] = "—",
    ["&ndash;"] = "–",
    ["&lsquo;"] = "'",
    ["&rsquo;"] = "'",
    ["&ldquo;"] = "\"",
    ["&rdquo;"] = "\"",
    ["&bull;"] = "•",
    ["&middot;"] = "·",
    ["&laquo;"] = "«",
    ["&raquo;"] = "»",
    ["&times;"] = "×",
    ["&divide;"] = "÷",
    ["&cent;"] = "¢",
    ["&pound;"] = "£",
    ["&euro;"] = "€",
    ["&yen;"] = "¥",
    ["&sect;"] = "§",
    ["&deg;"] = "°",
    ["&plusmn;"] = "±",
    ["&para;"] = "¶",
    ["&micro;"] = "µ",
    ["&not;"] = "¬",
    ["&frac14;"] = "¼",
    ["&frac12;"] = "½",
    ["&frac34;"] = "¾",
    ["&iexcl;"] = "¡",
    ["&iquest;"] = "¿",
    ["&szlig;"] = "ß",
    ["&agrave;"] = "à",
    ["&aacute;"] = "á",
    ["&acirc;"] = "â",
    ["&atilde;"] = "ã",
    ["&auml;"] = "ä",
    ["&aring;"] = "å",
    ["&aelig;"] = "æ",
    ["&ccedil;"] = "ç",
    ["&egrave;"] = "è",
    ["&eacute;"] = "é",
    ["&ecirc;"] = "ê",
    ["&euml;"] = "ë",
    ["&igrave;"] = "ì",
    ["&iacute;"] = "í",
    ["&icirc;"] = "î",
    ["&iuml;"] = "ï",
    ["&ntilde;"] = "ñ",
    ["&ograve;"] = "ò",
    ["&oacute;"] = "ó",
    ["&ocirc;"] = "ô",
    ["&otilde;"] = "õ",
    ["&ouml;"] = "ö",
    ["&oslash;"] = "ø",
    ["&ugrave;"] = "ù",
    ["&uacute;"] = "ú",
    ["&ucirc;"] = "û",
    ["&uuml;"] = "ü",
    ["&yuml;"] = "ÿ",
}

-----------------------------------------------------------
-- Patterns
-----------------------------------------------------------
local PATTERNS = {
    START_TAG = "^<%s*([%w%-:]+)([^>]*)>",
    END_TAG = "^<%s*/%s*([%w%-:]+)%s*>",
    SELF_CLOSING = "^<%s*([%w%-:]+)([^/>]*)%s*/>",
    COMMENT = "^<!%-%-%s*(.-)%s*%-%->",
    DOCTYPE = "^<!DOCTYPE%s+[^>]*>",
    ATTR_NAME = "([%w%-:]+)",
    ATTR_VALUE_QUOTED = '=(%s*["\'])([^"\']*)["\']',
    ATTR_VALUE_UNQUOTED = "=(%s*)([^%s>]+)",
    WHITESPACE = "^%s+",
    TEXT = "^[^<]+",
}

local function decodeEntities(text)
    if not text then return "" end
    text = tostring(text)
    
    for entity, char in pairs(HTML_ENTITIES) do
        text = text:gsub(entity, char)
    end
    
    text = text:gsub("&#(%d+);", function(decimal)
        local num = tonumber(decimal)
        if num and num >= 32 and num <= 1114111 then 
            return utf8.char(num)
        end
        return ""
    end)
    
    text = text:gsub("&#[xX](%x+);", function(hex)
        local num = tonumber("0x" .. hex)
        if num and num >= 32 and num <= 1114111 then 
            return utf8.char(num)
        end
        return ""
    end)
    
    return text
end

-----------------------------------------------------------
-- Tokenizer
-----------------------------------------------------------
local function Tokenizer(html)
    local tokens = {}
    local pos = 1
    local len = #html
    
    local function peek(offset)
        offset = offset or 0
        return html:sub(pos + offset, pos + offset)
    end
    
    local function advance(count)
        count = count or 1
        pos = pos + count
        return pos <= len
    end
    
    local function remaining()
        return html:sub(pos)
    end
    
    local function addToken(tokenType, data)
        table.insert(tokens, {
            type = tokenType,
            data = data or {},
            position = pos
        })
    end
    
    while pos <= len do
        local rem = remaining()
        
        if pos == 1 then
            local wsMatch = rem:match(PATTERNS.WHITESPACE)
            if wsMatch then
                advance(#wsMatch)
                continue
            end
        end
        
        local doctypeMatch = rem:match(PATTERNS.DOCTYPE)
        if doctypeMatch then
            addToken(TokenType.DOCTYPE, { content = doctypeMatch })
            advance(#doctypeMatch)
            continue
        end
        
        local commentStart, commentEnd, commentContent = rem:find(PATTERNS.COMMENT)
        if commentStart == 1 then
            addToken(TokenType.COMMENT, { content = commentContent })
            advance(commentEnd)
            continue
        end
        
        local selfStart, selfEnd, selfTag, selfAttrs = rem:find(PATTERNS.SELF_CLOSING)
        if selfStart == 1 then
            addToken(TokenType.START_TAG, {
                name = selfTag:lower(),
                attributes = selfAttrs,
                selfClosing = true
            })
            advance(selfEnd)
            continue
        end
        
        local startStart, startEnd, startTag, startAttrs = rem:find(PATTERNS.START_TAG)
        if startStart == 1 then
            addToken(TokenType.START_TAG, {
                name = startTag:lower(),
                attributes = startAttrs,
                selfClosing = false
            })
            advance(startEnd)
            continue
        end
        
        local endStart, endEnd, endTag = rem:find(PATTERNS.END_TAG)
        if endStart == 1 then
            addToken(TokenType.END_TAG, {
                name = endTag:lower()
            })
            advance(endEnd)
            continue
        end
        
        local textMatch = rem:match(PATTERNS.TEXT)
        if textMatch then
            local decodedText = decodeEntities(textMatch)
            if decodedText:match("%S") then 
                addToken(TokenType.CHARACTER, { content = decodedText })
            end
            advance(#textMatch)
            continue
        end
        
        advance(1)
    end
    
    addToken(TokenType.END_OF_FILE)
    return tokens
end

-----------------------------------------------------------
-- Parse Attributes
-----------------------------------------------------------
function HtmlParser.parseAttributes(attrString)
    local attrs = {}
    if not attrString or attrString == "" then
        return attrs
    end
    
    attrString = attrString:match("^%s*(.-)%s*$") or attrString
    
    local i = 1
    while i <= #attrString do
        local wsStart, wsEnd = attrString:find("^%s+", i)
        if wsStart then
            i = wsEnd + 1
            continue
        end
        
        local nameStart, nameEnd, attrName = attrString:find("^([%w%-:_%.]+)", i)
        if not attrName then
            break
        end
        
        local key = attrName:lower()
        i = nameEnd + 1
        
        wsStart, wsEnd = attrString:find("^%s*", i)
        if wsStart then
            i = wsEnd + 1
        end
        
        local eqStart, eqEnd = attrString:find("^=", i)
        if eqStart then
            i = eqEnd + 1
            
            wsStart, wsEnd = attrString:find("^%s*", i)
            if wsStart then
                i = wsEnd + 1
            end
            
            local quote = attrString:sub(i, i)
            if quote == '"' or quote == "'" then
                local valueStart = i + 1
                local valueEnd = attrString:find(quote, valueStart, true)
                if valueEnd then
                    local value = attrString:sub(valueStart, valueEnd - 1)
                    attrs[key] = decodeEntities(value)
                    i = valueEnd + 1
                else
                    attrs[key] = true
                    break
                end
            else
                local valueStart, valueEnd, value = attrString:find("^([^%s>]+)", i)
                if value then
                    attrs[key] = decodeEntities(value)
                    i = valueEnd + 1
                else
                    attrs[key] = true
                end
            end
        else
            attrs[key] = true
        end
    end
    
    return attrs
end

-----------------------------------------------------------
-- Parse
-----------------------------------------------------------
function HtmlParser.parse(html)
    if not html or html == "" then
        return { tag = "root", attributes = {}, children = {} }
    end
    
    local tokens = Tokenizer(html)
    local root = { tag = "root", attributes = {}, children = {} }
    local stack = { root }
    local current = root
    
    local headContent = { tag = "head", attributes = {}, children = {} }
    local titleContent = ""
    local metaTags = {}
    
    for i, token in ipairs(tokens) do
        if token.type == TokenType.DOCTYPE then
            root.doctype = token.data.content
            
        elseif token.type == TokenType.START_TAG then
            local tagName = token.data.name
            local node = {
                tag = tagName,
                attributes = HtmlParser.parseAttributes(token.data.attributes),
                children = {},
                parent = current
            }
            
            if tagName == "head" then
                headContent = node
            elseif tagName == "meta" then
                table.insert(metaTags, node)
            end
            
            table.insert(current.children, node)
            
            if not (VOID_ELEMENTS[tagName] or token.data.selfClosing) then
                table.insert(stack, node)
                current = node
            end
            
        elseif token.type == TokenType.END_TAG then
            local tagName = token.data.name
            
            if VOID_ELEMENTS[tagName] then
                continue
            end
            
            if tagName == "title" and current.tag == "title" then
                for _, child in ipairs(current.children) do
                    if type(child) == "string" then
                        titleContent = titleContent .. child
                    end
                end
            end
            
            local found = false
            for j = #stack, 1, -1 do
                if stack[j].tag == tagName then
                    while #stack > j do
                        table.remove(stack)
                    end
                    table.remove(stack)
                    current = stack[#stack] or root
                    found = true
                    break
                end
            end
            
            if not found and tagName ~= "html" and tagName ~= "body" then
                warn("HTML Parser: Unmatched closing tag '" .. tagName .. "'")
            end
            
        elseif token.type == TokenType.CHARACTER then
            local text = token.data.content
            if text ~= "" then
                table.insert(current.children, text)
            end
            
        elseif token.type == TokenType.COMMENT then
            
        end
    end
    
    -- Add metadata
    root.metadata = {
        title = titleContent,
        head = headContent,
        meta = metaTags,
        doctype = root.doctype
    }
    
    return root
end

-----------------------------------------------------------
-- Tokenize
-----------------------------------------------------------
function HtmlParser.tokenize(html)
    return Tokenizer(html)
end

-----------------------------------------------------------
-- Normalize Whitespace
-----------------------------------------------------------
function HtmlParser.normalizeWhitespace(text)
    if not text then return "" end
    return text:gsub("%s+", " ")
end

-----------------------------------------------------------
-- Parse With Error Handling
-----------------------------------------------------------
function HtmlParser.parseWithErrorHandling(html)
    local success, result = pcall(HtmlParser.parse, html)
    if success then
        return result, nil
    else
        return nil, result
    end
end

return HtmlParser
