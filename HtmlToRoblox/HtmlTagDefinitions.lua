-----------------------------------------------------------
-- Variables
-----------------------------------------------------------
local TagDefinitions = {}

local defs = {
    ["!--"]       = { ignore = true },
    ["#comment"]  = { ignore = true },

    head   = { ignore = true },
    meta   = { void = true,  ignore = true },
    link   = { void = true,  ignore = true },
    script = { ignore = true },
    style  = { ignore = true },
    noscript = { ignore = true },

    area    = { void = true },
    base    = { void = true },
    br      = { void = true },
    col     = { void = true },
    command = { void = true },
    embed   = { void = true },
    hr      = { void = true },
    img     = { void = true },
    input   = { void = true },
    keygen  = { void = true },
    param   = { void = true },
    source  = { void = true },
    track   = { void = true },
    wbr     = { void = true },
    main    = {},
    slot    = { void = true },

    h1 = { component = "p" },
    h2 = { component = "p" },
    h3 = { component = "p" },
    h4 = { component = "p" },
    h5 = { component = "p" },
    h6 = { component = "p" },

    b  = { component = "span", defaults = { Font = Enum.Font.SourceSansBold } },
    strong = { component = "span", defaults = { Font = Enum.Font.SourceSansBold } },
    i  = { component = "span", defaults = { Font = Enum.Font.SourceSansItalic } },
    em = { component = "span", defaults = { Font = Enum.Font.SourceSansItalic } },
    nobr = { component = "span" },

    form = {},
    fieldset = {},
    legend = {},
    label = {},
    button = {},
    select = {},
    option = {},
    optgroup = {},
    textarea = {},
    
    html = {}, body = {}, div = {}, span = {}, p = {}, a = {},
    ul = {}, ol = {}, li = {}, table = {}, tr = {}, td = {}, th = {},
    thead = {}, tbody = {}, tfoot = {}, caption = {},
    section = {}, article = {}, header = {}, footer = {}, nav = {}, aside = {},
    
    figure = {},
    figcaption = {},
    details = {},
    summary = {},
    mark = {},
    small = {},
    del = {},
    ins = {},
    sub = {},
    sup = {},
    
    svg = {},
    g = {},
}

-----------------------------------------------------------
-- Functions
-----------------------------------------------------------
TagDefinitions.definitions = defs

function TagDefinitions.getDefinition(tag: string)
    return defs[string.lower(tag)]
end

function TagDefinitions.getRegistryTag(tag: string): string
    local info = defs[string.lower(tag)]
    if info and type(info.component) == "string" then
        return info.component
    end
    return string.lower(tag)
end

function TagDefinitions.isVoid(tag: string): boolean
    local info = defs[string.lower(tag)]
    return info ~= nil and info.void == true
end

function TagDefinitions.shouldIgnore(tag: string): boolean
    local info = defs[string.lower(tag)]
    return info ~= nil and info.ignore == true
end

function TagDefinitions.getVoidElementSet()
    local set = {}
    for tag, info in pairs(defs) do
        if type(info) == "table" and info.void == true then
            set[tag] = true
        end
    end
    return set
end

return TagDefinitions