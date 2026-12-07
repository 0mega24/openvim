-- Shared mutable state for openvim; all modules require this table.
local S = {}

S.MAX_UNDO = 100

-- Sets every field to its start value. Called when the module loads and at the start of
-- every main() invocation: OC caches require() results, so without this S.running stays
-- false after the first run and the editor soft-locks on every later open.
function S.reset()
    S.buf      = { "" }
    S.cx       = 1
    S.cy       = 1
    S.want     = nil      -- column that j/k/G keep (Vim's curswant); nil = S.cx
    S.mode     = "normal" -- normal | insert | command | visual | search
    S.filename = nil
    S.message  = ""
    S.cmdline  = ""
    S.scrollY  = 0
    S.scrollX  = 0
    S.running  = true
    S.modified = false

    S.undoStack = {}
    S.redoStack = {}
    S.undoBase  = nil   -- buffer before the change being made (see edit.snapshot)
    S.batchUndo = false -- see edit.snapshot
    S.uLine     = nil   -- for U: { row, text } the last changed line had before its changes

    -- visual mode: anchor, kind ("v", "V" or "B" for block) and the last selection for gv
    S.vx, S.vy   = 1, 1
    S.vmode      = "v"
    S.lastVisual = nil

    S.W, S.H, S.textH = 1, 1, 1

    -- registers: name -> { lines = {...}, line = linewise }; '"' is the unnamed register
    S.regs = { ['"'] = { lines = {}, line = true } }
    S.reg  = nil -- register named by the current command ("x), consumed by its yank or put
    S.regOne = false -- the delete uses a motion whose text goes to "1 (see edit.setReg)
    S.marks = {} -- name -> { row, col }

    -- normal mode: keys of the command typed so far (tokens, see vim/input.lua)
    S.keys = {}

    -- mappings (see vim/input.lua): per mode n, v, i; keys waiting for a longer match;
    -- how deep mappings are playing; the <leader> key
    S.maps     = { n = {}, v = {}, i = {} }
    S.mapKeys  = {}
    S.mapDepth = 0
    S.leader   = "\\"

    -- insert mode: count and kind of the command that started it, and the keys typed,
    -- so "3ifoo<Esc>" and "2ox<Esc>" can repeat the text; replace is true for R
    S.insCount = 1
    S.insKind  = "i"
    S.insKeys  = {}
    S.replace  = false
    S.blockIns = nil      -- block I/A/c: rows that get the typed text (vim/visual.lua)

    -- dot repeat: the last change ({ count, reg, keys }) and the keys of one in progress
    S.lastChange = nil
    S.dotKeys    = nil

    -- macros (kept in registers as key text): the register being recorded, whether
    -- the recording appends (qA), its keys so far, and the last macro played
    S.recording    = nil
    S.recordAppend = false
    S.macroRec     = {}
    S.lastMacro    = nil
    S.replay       = 0     -- depth of macro/dot playback; played keys are not recorded again
    S.inDot        = false -- true while . plays the last change: it must not replace it

    -- last f/t/F/T for ; and , repeat: { ftype = "f"|"t"|"F"|"T", ch = "x" }
    S.lastFt = nil

    -- search
    S.lastSearch    = nil
    S.lastSearchDir = "/" -- '/' forward, '?' backward
    S.searchDir     = "/" -- direction being typed now
    S.view          = nil   -- the page open in "view" mode (vim/view.lua)
    S.userCommands  = {}    -- :Name commands from plugins: name -> { fn, desc }
    S.hooks         = {}    -- plugin handlers: event -> { { fn, where }, ... } (vim/plugin.lua)
    S.ftMaps        = {}    -- filetype plugin mappings: ft -> { n = {}, v = {}, i = {} }
    S.ftLoaded      = {}    -- file types whose plugins have run
    S.messageErr    = false -- S.message is an error (drawn in the error colours)
    S.filetype      = nil   -- file type of the buffer ("lua", "json", ...); see vim/syntax.lua
    S.hlHidden      = false -- :noh hid the match highlight (until the next search)
    S.searchOp      = nil -- operator waiting for a / or ? motion (d/foo<CR>)

    -- render bookkeeping
    S.prevScrollY = -1
    S.prevScrollX = 0
    S.prevCy      = 0
    S.prevNw      = -1
    S.prevBufLen  = 0
    S.prevSyn     = nil
    S.prevHl      = false -- pattern highlighted in the last frame
    S.rowText     = {}    -- line each screen row shows (false: past the end), for render
    S.rowMl       = {}    -- syntax state it was drawn with (false: none)
    S.prevStatus  = nil   -- status line as drawn (mode, file, message), nil: draw it all
    S.prevRight   = ""    -- the position part of it
    S.prevMode    = "normal"
    S.bufDirty    = true
    S.mlCache     = {}
    S.dirtyFrom   = 1
    S.dirtyTo     = 0

    -- GPU color cache
    S._curFg = -1
    S._curBg = -1
end

S.reset()

return S
