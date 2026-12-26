local core = require("ascendance.core")
local data = require("ascendance.data.weapons")

local API = core.api {
    main_type = { "app.WeaponUtil", "getCurrentWeaponType(System.Int32)" },
    reserve_type = { "app.WeaponUtil", "getCurrentReserveWeaponType()" },
    table = { "app.WeaponUtil", "getOuterWeaponUserData(app.WeaponDef.TYPE)" },
    main_id = { "app.WeaponUtil", "getCurrentOuterWeaponId(System.Int32)" },
    reserve_id = { "app.WeaponUtil", "getCurrentOuterReserveWeaponId()" },
    id = { "app.user_data.OuterWeaponData.cData", "get_Id()" },
    clone = { "System.Object", "MemberwiseClone()" },
    package = { "app.user_data.PlayerWeaponList.cData", "get_WeaponPackage()" },
    register = { "app.cPlayerCatalogHolder", "addWeaponSetPackage(app.WeaponDef.TYPE, System.Int32, app.cWeaponSetPackage)" },
    old = { "app.cHunterLoader", "get_OldCreateInfo()" },
    current = { "app.cHunterLoader", "get_CurrentCreateInfo()" },
    loading = { "app.cHunterLoader", "get_NowLoading()" },
    infos = { "app.EquipBoxController", "get__EquipInfo()" },
    main = { "app.EquipBoxController", "get_IsTargetMainWeapon()" },
    count = { "System.Collections.Generic.List`1<app.EquipBoxController.EquipInfo>", "get_Count()" },
    add = { "System.Collections.Generic.List`1<app.EquipBoxController.EquipInfo>", "Add(app.EquipBoxController.EquipInfo)" },
    row = { "System.Collections.Generic.List`1<app.EquipBoxController.EquipInfo>", "get_Item(System.Int32)" },
    init = { "app.EquipBoxController.EquipInfo", ".ctor(app.user_data.OuterWeaponData.cData, app.WeaponDef.TYPE)" },
    icon = { "app.cGUIEquipBoxBase", "updateIcon(System.Int32, System.Boolean)" },
    overview = { "app.GUI080200", "get__HunterOverview()" },
    display = { "app.EquipAppearanceHunterOverviewPartsBase", "updateValues(System.Boolean)" },
    item = { "app.EquipAppearanceHunterOverviewPartsBase", "getItem(app.EquipAppearanceHunterOverviewPartsBase.EQUIP_TYPE, app.EquipAppearanceHunterOverviewPartsBase.COLUMN_TYPE)" },
    message = { "via.gui.Text", "set_Message(System.String)" },
    panel = { "app.cGUIEquipGridPartsBase", "get_PanelAddIcon()" },
    clear = { "app.IconUtil", "clearIconAdd(via.gui.Panel)" },
    stamp = { "app.IconUtil", "setAddPartsType(via.gui.Panel, app.IconDef.AddIcon)" },
    context = { "app.cPlayerContextHolder", "get_Hunter()" },
    created = { "app.cHunterContext", "get_CreateInfo()" },
    handling = { "app.HunterCharacter", "get_WeaponHandling()" },
}

local utility = sdk.find_type_definition("app.WeaponUtil")
local main_type = utility:get_method(API.main_type)
local reserve_type = utility:get_method(API.reserve_type)
local outer_table = utility:get_method(API.table)
local main_id = utility:get_method(API.main_id)
local reserve_id = utility:get_method(API.reserve_id)
local icons = sdk.find_type_definition("app.IconUtil")
local clear = icons:get_method(API.clear)
local stamp = icons:get_method(API.stamp)
local check = core.enum("app.IconDef.AddIcon", "CHECK")
local language = sdk.find_type_definition("via.gui.GUISystem"):get_method("get_MessageLanguage()")
local invalid = core.enum("app.WeaponDef.TYPE", "INVALID")
local ready = core.enum("app.cPlayerManageControl.INSTANTIATE_PHASE", "EXIST_INSTANCE")
local idle = core.enum("app.cPlayerManageControl.RELOAD_PHASE", "NONE")
local column = core.enum("app.EquipAppearanceHunterOverviewPartsBase.COLUMN_TYPE", "ICON")

-- One entry per weapon slot: the profile key, its fields in cHunterCreateInfo and cEquipParam, its overview row.
local slots = {
    {
        key = "weapon",
        kind = "_WpType",
        model = "_WpModelID",
        line = core.enum("app.EquipAppearanceHunterOverviewPartsBase.EQUIP_TYPE", "WEAPON"),
    },
    {
        key = "reserve",
        kind = "_ReserveWpType",
        model = "_ReserveWpModelID",
        line = core.enum("app.EquipAppearanceHunterOverviewPartsBase.EQUIP_TYPE", "RESERVE_WEAPON"),
    },
}

local f, catalog, box, pending
local rows, names, packages, loading = {}, {}, {}, {}

local function chosen(slot, kind, profile)
    profile = profile or f.active() and f.profile()
    local choices = profile and profile[slot.key]
    return choices and rows[kind] and rows[kind][choices[names[kind]]]
end

local function wearing(profile)
    for _, slot in ipairs(slots) do
        local choices = profile and profile[slot.key]
        if choices and next(choices) then
            return true
        end
    end

    return false
end

local function catalog_list(kind)
    return f.load("PlayerWeaponList", string.format("GameDesign/Ascendance/Fashion/Wp%02dList.user", kind))
end

local function package(row)
    if not packages[row] then
        local list = catalog_list(row.kind)
        local entries = list and core.array(list:get_field("_DataList"))
        local set

        for i = 0, (entries and entries:get_size() or 0) - 1 do
            local entry = entries:get_element(i)
            if entry:get_field("_WeaponID") == row.model then
                set = entry:call(API.package)
            end
        end

        if not set then
            return
        end

        catalog = catalog or sdk.create_instance("app.cPlayerCatalogHolder"):add_ref()
        catalog:call(API.register, row.kind, row.model, set)
        packages[row] = set
    end

    return packages[row]
end

local function label(object, row)
    if object then
        object:call(API.message, row.name[language:call(nil)] or row.name[1])
    end
end

local function current_type(slot)
    if slot == slots[1] then
        return main_type:call(nil, -1)
    end

    return reserve_type:call(nil)
end

local function set(p, slot, kind, row)
    local profile = f.profile(p.slot)
    local choices = f.copy(profile and profile[slot.key])
    choices[names[kind]] = row and row.id
    f.save(p.slot, slot.key, choices)
    pending = true
end

local function refresh(list, index)
    local panel = f.preview.gui:call(API.overview)
    if panel and panel:get_field("_ItemGrid") then
        panel:call(API.display, false)
    end

    list.object:get_field("TargetBox"):call(API.icon, index, false)
end

local function fill(state)
    box = nil
    local controller = state.object
    local p = f.preview
    if not f.active() or not p or not core.same(p.gui, controller:get_field("EquipAppearance")) then
        return
    end

    local slot = controller:call(API.main) and slots[1] or slots[2]
    local kind = current_type(slot)
    local infos = controller:call(API.infos)
    local list = { object = controller, slot = slot, kind = kind, rows = {}, positions = {}, outers = {} }
    local values = rows[kind] and outer_table:call(nil, kind)
    values = values and core.array(values:get_field("_Values"))
    -- The first base game row of the weapon type supplies the native box icon.
    local carrier = values and values:get_size() > 0 and values:get_element(0)

    for _, row in ipairs(carrier and data or {}) do
        if row.kind == kind and package(row) then
            local outer = carrier:call(API.clone):add_ref()
            local info = sdk.create_instance("app.EquipBoxController.EquipInfo", true):add_ref()
            -- The constructor finds the icon through the row's model (0x41319a7).
            info:call(API.init, outer, kind)
            outer:set_field("_ModelId", row.model)

            if info:get_field("_WeaponTextureInfo") then
                local index = infos:call(API.count)
                infos:call(API.add, info)
                list.rows[index], list.positions[row] = row, index
                list.outers[outer:get_address()] = row
            end

            info:release()
            outer:release()
        end
    end

    box = list
end

-- A closed box leaves its addresses behind, so the model has to agree too.
local function added(outer)
    local row = box and box.outers[sdk.to_int64(outer)]
    return row and sdk.to_managed_object(outer):get_field("_ModelId") == row.model and row
end

local function current(args)
    if box and box.object:get_address() == sdk.to_int64(args[2]) and f.preview and f.preview.slot == f.slot() then
        return box
    end
end

local function decide(args)
    local list = current(args)
    if not list or not f.active() then
        return
    end

    local index = sdk.to_int64(args[5]) & 0xffffffff
    local row = list.rows[index]
    local worn = chosen(list.slot, list.kind, f.profile(f.preview.slot))
    if not row and not worn then
        return
    end

    set(f.preview, list.slot, list.kind, row ~= worn and row or nil)

    if not row then
        -- decide takes off the row that is already worn (0xa05d011).
        local outer = list.object:call(API.infos):call(API.row, index):get_field("_OuterWeapon")
        local saved = list.slot == slots[1] and main_id:call(nil, -1) or reserve_id:call(nil)
        if outer:call(API.id) ~= saved then
            return
        end
    end

    refresh(list, index)
    return sdk.PreHookResult.SKIP_ORIGINAL
end

local function equipped(args, state)
    local worn = box and f.preview and chosen(box.slot, box.kind, f.profile(f.preview.slot))
    local row = added(args[3])
    if row or worn then
        state.parts, state.marked = sdk.to_managed_object(args[2]), row and row == worn
    end
end

-- setEquipStateWeapon marks the row whose id is in the save (0x7292eea), which an added row shares with its carrier.
local function marked(state)
    local panel = state.parts and state.parts:call(API.panel)
    if panel then
        clear:call(nil, panel)

        if state.marked then
            stamp:call(nil, panel, check)
        end
    end
end

local function mark(state)
    local list = state.list
    local row = list and chosen(list.slot, list.kind, f.profile(f.preview.slot))
    if row and list.positions[row] then
        list.object:get_field("TargetBox"):call(API.icon, list.positions[row], false)
    end
end

local function name(args, state)
    local row = added(args[3])
    if row then
        state.view, state.row = sdk.to_managed_object(args[2]), row
    end
end

local function display(state)
    local p = f.preview
    local panel = p and f.active() and p.slot == f.slot() and p.gui:call(API.overview)
    if not panel or panel:get_address() ~= state.panel or not panel:get_field("_ItemGrid") then
        return
    end

    for _, slot in ipairs(slots) do
        local row = chosen(slot, current_type(slot), f.profile(p.slot))
        if row then
            label(core.find_control(panel:call(API.item, slot.line, column), "PNL_txt/txt_EquipName"), row)
        end
    end
end

local function player()
    local control = f.player()
    return control, control and control:get_field("_HunterLoader")
end

local function before_load(args, state)
    if not pending and not (f.active() and wearing(f.profile())) and not next(loading) then
        return
    end

    local id = f.thread_id()
    state.id, state.previous = id, loading[id]
    loading[id] = nil
    local _, loader = player()
    local info = loader and loader:get_address() == sdk.to_int64(args[2]) and loader:get_field("_NextCreateInfo")
    if not info then
        return
    end

    local load = { slots = {}, calls = {} }

    for _, slot in ipairs(slots) do
        local kind = info:get_field(slot.kind)
        if kind ~= invalid then
            local row = chosen(slot, kind)
            if row and not package(row) then
                pending = true
                return
            end

            load.slots[#load.slots + 1] = { kind = kind, model = info:get_field(slot.model), row = row }
        end
    end

    loading[id] = load

    if pending then
        -- prefabStandby keeps the weapons when its old copy matches (0x60233b6).
        local old = loader:call(API.old)
        if old then
            state.old, state.model = old, old:get_field("_WpModelID")
            old:set_field("_WpModelID", state.model ~ 1)
        end

        pending = nil
    end
end

local function after_load(state)
    if state.id then
        loading[state.id] = state.previous
    end

    if state.old then
        state.old:set_field("_WpModelID", state.model)
    end
end

local function request(method)
    return function(args)
        local kind = sdk.to_int64(args[3]) & 0xffffffff
        local model = sdk.to_int64(args[4]) & 0xffffffff
        local row = rows[kind] and rows[kind][tostring(model)]
        local load = not row and next(loading) and loading[f.thread_id()]

        if load then
            -- prefabStandby asks for the main weapon, then for the reserve weapon (0x60235ac, 0x6023a19).
            local key = method .. (sdk.to_int64(args[5]) & 1)
            local number = (load.calls[key] or 0) + 1
            load.calls[key] = number
            local slot = load.slots[number]
            row = slot and slot.kind == kind and slot.model == model and slot.row
        end

        if row and package(row) then
            args[2] = sdk.to_ptr(catalog:get_address())
            args[4] = sdk.to_ptr(row.model)
        end
    end
end

local function update()
    if not pending then
        return
    end

    local control, loader = player()
    if not f.slot() or not f.hunter() or not loader or control:get_field("_InstantiatePhase") ~= ready
        or control:get_field("_ReloadPhase") ~= idle or control:get_field("_IsRequestedReloadCreating")
        or loader:call(API.loading) then
        return
    end

    local info = loader:call(API.current)

    for _, slot in ipairs(info and slots or {}) do
        local row = chosen(slot, info:get_field(slot.kind))
        if row and not package(row) then
            return
        end
    end

    if info then
        f.reload(control, info)
    end
end

-- The weapon sound switch is looked up by cHunterCreateInfo._WpModelID (base 0xa0a6168), which stays the carrier's.
local function voice(args, state)
    local hunter = sdk.to_managed_object(args[2]):get_field("_Hunter")
    local row = hunter and core.same(hunter, f.hunter()) and chosen(slots[1], current_type(slots[1]))
    state.info = row and hunter:get_field("_ContextHolder"):call(API.context):call(API.created)

    if state.info then
        state.model = state.info:get_field(slots[1].model)
        state.info:set_field(slots[1].model, row.model)
    end
end

local function voiced(state)
    if state.info then
        state.info:set_field(slots[1].model, state.model)
    end
end

-- Wp04Def.getGimmickMotType only knows base game models, so the handling keeps the carrier's gimmick motion type.
local function gimmick()
    local hunter = f.hunter()
    local row = hunter and chosen(slots[1], current_type(slots[1]))
    if row and row.gimmick then
        hunter:call(API.handling):set_field("_WpGimmickMotType", row.gimmick)
    end
end

local function swap()
    local slot = f.active() and f.slot()
    local profile = slot and f.profile(slot)
    if profile and (profile.weapon or profile.reserve) then
        local main = profile.weapon
        f.save(slot, "weapon", profile.reserve)
        f.save(slot, "reserve", main)
    end
end

return function(fashion)
    f = fashion

    for _, row in ipairs(data) do
        row.kind = core.enum("app.WeaponDef.TYPE", row.type)
        row.id = tostring(row.model)
        rows[row.kind] = rows[row.kind] or {}
        rows[row.kind][row.id] = row
        names[row.kind] = row.type
        -- The list's rows arrive some frames after the first request.
        catalog_list(row.kind)
    end

    f.update_weapons = function()
        update()
        gimmick()
    end

    f.refresh_weapons = function()
        pending = pending or wearing(f.profile())
        update()
    end

    f.hook({ "app.GUI080200EquipBoxController", "setCurrentEquipBox(System.Boolean)" }, function(args, state)
        state.object = sdk.to_managed_object(args[2])
    end, fill)

    f.hook({ "app.GUI080200EquipBoxController", "decide(via.gui.Control, via.gui.SelectItem, System.UInt32)" }, decide)

    f.hook({ "app.GUI080200EquipBoxController", "activateCallback()" }, function(args, state)
        state.list = current(args)
    end, mark)

    f.hook({ "app.cGUIEquipGridPartsBase", "setEquipStateWeapon(app.user_data.OuterWeaponData.cData, app.WeaponDef.TYPE, System.Boolean)" }, equipped, marked)

    f.hook({ "app.cGUIEquipPreviewParts", "setOuterWeapon(app.user_data.OuterWeaponData.cData, app.user_data.WeaponData.cData)" }, name, function(state)
        if state.row then
            label(state.view:get_field("_EquipNameText"), state.row)
        end
    end)

    f.hook({ "app.EquipAppearanceHunterOverviewPartsBase", "updateValues(System.Boolean)" }, function(args, state)
        state.panel = sdk.to_int64(args[2])
    end, display)

    f.hook({ "app.cHunterLoader", "prefabStandby(app.cHunterCreateInfo, app.cHunterCreateInfo)" }, before_load, after_load)
    f.hook({ "app.cPlayerCatalogHolder", "duplicateWeaponPrefab(app.WeaponDef.TYPE, System.Int32, System.Boolean)" }, request("weapon"))
    f.hook({ "app.cPlayerCatalogHolder", "duplicateDummyWeaponPrefab(app.WeaponDef.TYPE, System.Int32, System.Boolean)" }, request("dummy"))
    f.hook({ "app.WeaponUtil", "swapOuterWeaponSaveData()" }, nil, swap)
    f.hook({ "app.snd_user_data.Hunter_Wp_SwitchAppData.Param_Weapon__WeaponModelID", "get_CurrentValue()" }, voice, voiced)
end
