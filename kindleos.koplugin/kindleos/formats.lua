-- Book formats KOReader can open but does not list by itself.
--   * .azw3 (Kindle KF8 books): KOReader's reader opens them fine, but it only knows the extension ".azw", so an
--     .azw3 file was invisible in the library and the file browser. Registered here with the same reader.
local Formats = {}

function Formats.register()
    local ok = pcall(function()
        local DocumentRegistry = require("document/documentregistry")
        if DocumentRegistry.filetype_provider["azw3"] then return end -- KOReader (or we) already did it
        local CreDocument = require("document/credocument")
        DocumentRegistry:addProvider("azw3", "application/vnd.amazon.mobi8-ebook", CreDocument, 90)
    end)
    return ok
end

return Formats
