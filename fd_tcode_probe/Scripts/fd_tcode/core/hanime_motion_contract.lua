-- Per-participant motion contract resolution for Playtest.
--
-- Playtest runs exclusively on the edition/rig-scoped all-contact contract.

local AllContactContract = require("fd_tcode.core.all_contact_contract")

local Contract = {}

function Contract.contact_pairs(_identity)
    return {}
end

function Contract.reference_directories(_identity)
    return {}
end

function Contract.resolve(entry, _identity)
    if type(entry) ~= "table" then
        return nil, "component is not in the unpacked skeleton catalog"
    end
    return AllContactContract.resolve(entry)
end

return Contract
