-- Only colours of the tier 2 GPU's 16-colour palette: other colours map to the nearest
-- one there, and the dark tints of the default scheme all become black.
return {
    syn = {
        normal = 0xcccccc, keyword = 0x6699ff, string = 0xffcc33, comment = 0x33cc33,
        number = 0xff6699, func = 0xffff33, builtin = 0xcc66cc, ocapi = 0x6699ff,
    },
    ui = {
        bg = 0x000000, text = 0xffffff, cursorLineBg = 0x333333, tilde = 0x333399,
        gutter = 0x336699, gutterCur = 0xffffff,
        foundFg = 0x000000, foundBg = 0xffcc33,
        ccFg = 0xcccccc, ccBg = 0x333333, ccFgCur = 0xffffff, ccBgCur = 0x333399,
        selFg = 0xffffff, selBg = 0x333399, cursorFg = 0x000000, cursorBg = 0xcccccc,
        statusFg = 0x000000, statusBg = 0xcccccc, errFg = 0xffffff, errBg = 0xff3333,
        cmdFg = 0xffffff, cmdBg = 0x000000,
    },
}
