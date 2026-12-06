-- en este archivo se definen constantes y se inicializan valores de por memoria,
-- tamaño de ventana, etc
-- ademas se definen las distintas etapas fetch decode y execute

local bit = require("bit")

local Chip8 = {}
Chip8.__index = Chip8

local MEM_SIZE = 4096
local FONT_START = 0x050
local PROGRAM_START = 0x200
local DISPLAY_W = 64
local DISPLAY_H = 32

-- array de la fuente
local FONT = {
  0x60, 0x90, 0x90, 0x90, 0x60, -- 0
  0x20, 0x60, 0x20, 0x20, 0x70, -- 1
  0xF0, 0x10, 0xF0, 0x80, 0x70, -- 2
  0xF0, 0x10, 0x30, 0x90, 0x70, -- 3
  0x20, 0x60, 0xa0, 0xF0, 0x20, -- 4
  0xF0, 0x80, 0xE0, 0x10, 0xF0, -- 5
  0xF0, 0x80, 0xC0, 0xA0, 0xE0, -- 6
  0xF0, 0x10, 0x20, 0x40, 0x80, -- 7
  0x60, 0x90, 0xF0, 0x90, 0x60, -- 8
  0x70, 0x90, 0xF0, 0x10, 0xF0, -- 9
  0x60, 0x90, 0xB0, 0xD0, 0x90, -- A
  0xE0, 0x90, 0xF0, 0x90, 0xE0, -- B
  0xF0, 0x80, 0x80, 0x80, 0x70, -- C
  0xE0, 0x90, 0x90, 0x90, 0xE0, -- D
  0x70, 0x80, 0xE0, 0x80, 0x70, -- E
  0x70, 0x80, 0xE0, 0x80, 0x80, -- F
}

-- constructor de Chip8
function Chip8.new()
    local self = setmetatable({}, Chip8)
    self.mem = {}           -- memoria
    for i = 0, MEM_SIZE - 1 do self.mem[i] = 0 end
    for i = 1, #FONT do self.mem[FONT_START + i - 1] = FONT[i] end -- fuente
    self.v = {}             -- registros v0 a vF
    for i = 0, 15 do self.v[i] = 0 end
    self.i = 0              -- registro index. guarda una dirección de memoria
    self.pc = PROGRAM_START -- program counter
    self.stack = {}         -- memoria stack
    self.delay = 0          -- delay timer
    self.sound = 0          -- sound timer
    self.display = {}       -- pantalla
    for i = 0, DISPLAY_W * DISPLAY_H - 1 do self.display[i] = 0 end
    self.keys = {}          -- teclas
    for i = 0, 15 do self.keys[i] = false end
    return self
end

Chip8.DISPLAY_W = DISPLAY_W
Chip8.DISPLAY_H = DISPLAY_H

-- se carga el archivo en memoria
function Chip8:load_rom_data(data)
    assert(#data <= MEM_SIZE-PROGRAM_START, "rom muy grande, no entra en memoria")
    for i = 1, #data do
        self.mem[PROGRAM_START + i - 1] = data:byte(i)
    end
end

function Chip8:load_rom(path)
    local f = assert(io.open(path, "rb"))
    local data = f:read("*a")
    f:close()
    self:load_rom_data(data)
end

-- fetch: como un opcode es de 2 bytes de largo, se necesita fetchear dos bytes seguidos
-- entonces se shiftea el primero para dar espacio al segundo y hacer un or logico para 
-- juntarlos

function Chip8:fetch()
    local opcode = bit.bor((bit.lshift(self.mem[self.pc], 8)), self.mem[self.pc + 1])
    self.pc = self.pc + 2
    return opcode
end

-- cada parte del opcode es algo, el primer nibble (4 bits) es el tipo de instruccion
-- el segundo es el primer registro
-- el tercero es el segundo registro
-- n es el nibble menos significativo
-- nn son los 2 nibbles menos significativo
-- nnn son los 3 nibbles menos significativo
function Chip8:decode(opcode)
    return {
        kind = bit.rshift(bit.band(opcode, 0xF000), 12),
        x    = bit.rshift(bit.band(opcode, 0x0F00), 8),
        y    = bit.rshift(bit.band(opcode, 0x00F0), 4),
        n    = bit.band(opcode, 0x000F),
        nn   = bit.band(opcode, 0x00FF),
        nnn  = bit.band(opcode, 0x0FFF)
    }
end

-- acá se ejecutan las instrucciones según el opcode
function Chip8:execute(opcode)
    local d = Chip8:decode(opcode)
    local k, x, y, n, nn, nnn = d.kind, d.x, d.y, d.n, d.nn, d.nnn

    
    if opcode == 0x00E0 then        -- clean
        for i = 0, DISPLAY_W * DISPLAY_H - 1 do self.display[i] = 0 end

    elseif k == 0x1 then            -- 1NNN: jump
        self.pc = nnn

    elseif k == 0x2 then            -- 2NNN: jump to subrutine
        table.insert(self.stack, self.pc)
        self.pc = nnn

    elseif opcode == 0x00EE then    -- 00EE: return from subrutine
        self.pc = table.remove(self.stack)

    elseif k == 0x3 then            -- 3XNN: jump if equal
        if self.v[x] == nn then self.pc = self.pc + 2 end

    elseif k == 0x4 then            -- 4XNN: jump if not equal
        if self.v[x] ~= nn then self.pc = self.pc + 2 end

    elseif k == 0x5 then            -- 5XY0: jump if vX and vY equal
        if self.v[x] == self.v[y] then self.pc = self.pc + 2 end

    elseif k == 0x9 then            -- 9XY0: jump if vX and vY not equal
        if self.v[x] ~= self.v[y] then self.pc = self.pc + 2 end

    elseif k == 0x6 then            -- 6XNN: set reg v[x] to nn
        self.v[x] = nn

    elseif k == 0x7 then            -- 7XNN: add value nn to v[x]
        self.v[x] = bit.band(self.v[x] + nn, 0xFF)
    elseif k == 0xA then            -- ANNN: set register I
        self.i = nnn

    elseif k == 0xD then            -- DXYN: draw on display
        -- tomo las posiciones de los pixeles x e y
        local px = self.v[x] % DISPLAY_W
        local py = self.v[y] % DISPLAY_H
        -- registro 16 en 0, las instrucciones la usan como bandera
        self.v[0xF] = 0
        -- por cada fila
        for row = 0, n - 1 do
            -- tomo el pixel
            local sprite = self.mem[self.i + row]
            -- por cada columna
            for col = 0, 7 do
                -- me fijo si el pixel está en 1, es decir, está prendido. si lo está, entonces
                if bit.band(sprite, bit.rshift(0x80, col)) ~= 0 then
                    local sx, sy = px + col, py + row
                    -- si los pixeles del sprite estan ubicados dentro del tamaño del display
                    if sx < DISPLAY_W and sy < DISPLAY_H then
                        local idx = sx + sy * DISPLAY_W
                        -- seteo la bandera v16 en 1 si ese pixel en el display esta encendido
                        if self.display[idx] == 1 then self.v[0xF] = 1 end
                        -- y lo prendo o lo dejo como está según si ya esta prendido o no
                        self.display[idx] = bit.bxor(self.display[idx], 1)
                    end
                end
            end
        end

    -- instrucciones logicas y aritmeticas
    elseif k == 0x8 then
        if n == 0x0 then
            self.v[x] = self.v[y]
        elseif n == 0x1 then
            self.v[x] = bit.bor(self.v[x], self.v[y])
        elseif n == 0x2 then
            self.v[x] = bit.band(self.v[x], self.v[y])
        elseif n == 0x3 then
            self.v[x] = bit.bxor(self.v[x], self.v[y])
        elseif n == 0x4 then
            local sum = self.v[x] + self.v[y]
            self.v[x] = bit.band(sum, 0xFF)
            self.v[0xF] = (sum > 255) and 1 or 0
        elseif n == 0x5 then
            local vx, vy = self.v[x], self.v[y]
            self.v[x] = bit.band(vx - vy, 0xFF)
            self.v[0xF] = (vx >= vy) and 1 or 0
        elseif n == 0x7 then
            local vx, vy = self.v[x], self.v[y]
            self.v[x] = bit.band(vy - vx, 0xFF)
            self.v[0xF] = (vy >= vx) and 1 or 0
        elseif n == 0x6 then
            local vx = self.v[x]
            self.v[x] = bit.rshift(vx, 1)
            self.v[0xF] = bit.band(vx, 0x1)
        elseif n == 0xE then
            local vx = self.v[x]
            self.v[x] = bit.band(bit.lshift(vx, 1), 0xFF)
            self.v[0xF] = bit.rshift(vx, 7)
        end

    elseif k == 0xB then            -- branch
        local jump = nnn + self.v[0]
        self.pc = jump
    elseif k == 0xC then            -- random
        local num = math.random(0, 255)
        self.v[x] = bit.band(num, nn)

    elseif k == 0xE then
        if nn == 0x9E then
            if self.keys[self.v[x]] then self.pc = self.pc + 2 end
        elseif nn == 0xA1 then
            if not self.keys[self.v[x]] then self.pc = self.pc + 2 end
        end

    elseif k == 0xF then
        if nn == 0x07 then
            self.v[x] = self.delay
        elseif nn == 0x15 then
            self.delay = self.v[x]
        elseif nn == 0x18 then
            self.sound = self.v[x]

        -- sumar vX a I
        elseif nn == 0x1E then
            local sum = self.i + self.v[x]
            self.i = bit.band(sum, 0xFFF)
            self.v[0xF] = (sum > 0xFFF) and 1 or 0

        -- parar si alguna tecla está siendo presionada
        elseif nn == 0x0A then
            local pressed = nil
            for i = 0, 15 do
                if self.keys[i] then pressed = i break end
            end
            if pressed then
                self.v[x] = pressed
            else
                self.pc = self.pc - 2
            end
        
        -- font character
        elseif nn == 0x29 then
            self.i = FONT_START + bit.band(self.v[x], 0xF) * 5
        
        -- conversion decimal
        elseif nn == 0x33 then
            local num = self.v[x]
            local f = math.floor((num % 1000)/100)
            local s = math.floor((num % 100)/10)
            local t = math.floor((num % 10))

            self.mem[self.i] = f
            self.mem[self.i + 1] = s
            self.mem[self.i + 2] = t
        
        -- load y store
        elseif nn == 0x55 then
            for i = 0, x do self.mem[self.i + i] = self.v[i] end
        elseif nn == 0x65 then
            for i = 0, x do self.v[i] = self.mem[self.i + i] end
        end
        

        
    else
        print(string.format("opcode invalido: %04X en PC %03X", opcode, self.pc - 2))
    end
end

function Chip8:step()
    self:execute(self:fetch())
end

return Chip8
