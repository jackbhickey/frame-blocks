class_name GameInput
## One frame's input for GameRules: buttons held now, and buttons pressed this frame.

var left := false
var right := false
var soft_drop := false

var rotate_cw := false
var rotate_ccw := false
var hard_drop := false
## Up held (stick up, d-pad up, Space; the trigger too): menus that move things use it.
var hard_drop_held := false
var hold := false
## Hold's button held now (depth mode: grip held shows the hidden piece).
var hold_held := false

## Each controller's trigger pressed this frame (menus pick a side with them).
var trigger_left := false
var trigger_right := false
