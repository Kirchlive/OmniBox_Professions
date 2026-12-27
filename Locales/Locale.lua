OmniBoxProfessions.locales = {}
OmniBoxProfessions.L = setmetatable({}, { __index = function(_, key)
    local db = OmniBoxProfessions.db
    local strings = OmniBoxProfessions.locales[db and db.locale or GetLocale()]
    return strings and strings[key] or key
end })
