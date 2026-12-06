Chip8 = require("chip8")

local chip, cpu_acc, timer_acc = nil, 0, 0
local SCALE, CPU_HZ, TIMER_HZ = 20, 700, 60

-- mapeo de las teclas del emulador
local keymap = {
  ["1"]=0x1, ["2"]=0x2, ["3"]=0x3, ["4"]=0xC,
  ["q"]=0x4, ["w"]=0x5, ["e"]=0x6, ["r"]=0xD,
  ["a"]=0x7, ["s"]=0x8, ["d"]=0x9, ["f"]=0xE,
  ["z"]=0xA, ["x"]=0x0, ["c"]=0xB, ["v"]=0xF,
}

-- funcion que verifica si alguna de las teclas está siendo presionada,
-- poniendola en true en la lista de teclas si es así
function love.keypressed(key)
    local k = keymap[key]
    if k then chip.keys[k] = true end
end

-- lo contrario a la función anterior, si alguna de las teclas se deja de
-- presionar, entonces devuelve el valor a false
function love.keyreleased(key)
    local k = keymap[key]
    if k then chip.keys[k] = false end
end

-- función que decrementa los timers
function Chip8:tick_timers()
    if self.delay > 0 then self.delay = self.delay - 1 end
    if self.sound > 0 then self.sound = self.sound - 1 end
end

-- función que se ejecuta el iniciar el programa
function love.load(args)
    -- seteo la ventana según el ancho y largo y la escala
    love.window.setMode(Chip8.DISPLAY_W * SCALE, Chip8.DISPLAY_H * SCALE)
    chip = Chip8.new()
    -- verifico que se pasó alguna rom
    if args[1] then
        chip:load_rom(args[1])
    else
        print("uso: love . ruta/a/rom.ch8")
        love.event.quit(1)
    end
    
end

-- funcion que se ejecuta una vez por frame, actualizando
-- los acumuladores que indican "cuantas veces hay que ejecutar
-- algo"
function love.update(dt)
    cpu_acc = cpu_acc + dt * CPU_HZ
    while cpu_acc >= 1 do
        chip:step()
        cpu_acc = cpu_acc - 1
    end
    
    timer_acc = timer_acc + dt * TIMER_HZ
    while timer_acc >= 1 do
        chip:tick_timers()
        timer_acc = timer_acc - 1
    end
end

-- funcion que dibuja los bits en la pantalla
function love.draw()
    for i = 0, Chip8.DISPLAY_W * Chip8.DISPLAY_H - 1 do
        if chip.display[i] == 1 then
            local px, py = i % Chip8.DISPLAY_W, math.floor(i / Chip8.DISPLAY_W)
            love.graphics.rectangle("fill", px * SCALE, py * SCALE, SCALE, SCALE)
        end
    end
end