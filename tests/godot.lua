dofile("tests/host.lua")
local S=assert(dofile("extension/shadow.lua"))
local s=FakeSprite()
local f=assert(io.open("tests/godot/hero.tres","w"))
f:write(S.tres(s,"res://hero.png",2,S.animations(s))) f:close()

