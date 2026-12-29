-- Converts the house numbers dataset (SVHN) from MATLAB files to the .t7 files
-- that the Torch examples load. No MATLAB libraries are needed.
--
-- Download train_32x32.mat and test_32x32.mat (and extra_32x32.mat, if wanted)
-- from http://ufldl.stanford.edu/housenumbers/ into a folder, and run:
--    ravi convert_housenumbers.lua <folder> [train] [test] [extra]
--
-- The results are written to <folder>/housenumbers. Files that already exist
-- are kept. Without names, train and test are converted.

require 'torch'
require 'paths'

-- Tables to decode a Huffman code. 'fast' is indexed by the next 10 bits and has
-- symbol * 16 + length, or 0 if the code is longer than that.
local function huffman(lengths, first: integer, n: integer)
   local count: integer[], offset: integer[] = table.intarray(16, 0), table.intarray(16, 0)
   local symbols: integer[], fast: integer[] = table.intarray(n + 1, 0), table.intarray(1024, 0)
   for i = 0, n - 1 do
      local len: integer = lengths[first + i]
      if len > 0 then count[len] = count[len] + 1 end
   end
   for len = 2, 15 do offset[len] = offset[len - 1] + count[len - 1] end
   for i = 0, n - 1 do
      local len: integer = lengths[first + i]
      if len > 0 then
         offset[len] = offset[len] + 1
         symbols[offset[len]] = i
      end
   end
   local code: integer, index: integer = 0, 1
   for len = 1, 10 do
      for i = 1, count[len] do
         local reversed: integer = 0
         for bit = 0, len - 1 do
            if code & (1 << bit) ~= 0 then reversed = reversed | (1 << (len - 1 - bit)) end
         end
         for j = reversed, 1023, 1 << len do fast[j + 1] = symbols[index] * 16 + len end
         code = code + 1
         index = index + 1
      end
      code = code << 1
   end
   return count, symbols, fast
end

-- Unpacks a zlib stream (RFC 1950 and 1951). read() returns the next piece of
-- the input or nil, write() gets the output in pieces.
local function inflate(read, write)
   local input: integer[], inpos: integer, inlen: integer = table.intarray(65536, 0), 1, 0
   local window: integer[], wpos: integer, flushed: integer = table.intarray(65536, 0), 0, 0
   local buffer: integer, nbits: integer, padding: integer = 0, 0, 0
   local s1: integer, s2: integer = 1, 0 -- checksum

   local function fill()
      local s = read()
      if not s then return 0 end
      local n: integer = #s
      for i = 1, n, 4096 do
         local piece = {s:byte(i, math.min(i + 4095, n))}
         for j = 1, #piece do input[i + j - 1] = @integer(piece[j]) end
      end
      return n
   end

   local function flush(from: integer, to: integer)
      local a: integer, b: integer = s1, s2
      for i = from, to, 4096 do
         local last: integer = i + 4095
         if last > to then last = to end
         for j = i, last do
            a = a + window[j]
            b = b + a
         end
         a = a % 65521
         b = b % 65521
         write(string.char(table.unpack(window, i, last)))
      end
      s1 = a
      s2 = b
   end

   -- makes sure that there are at least 48 bits
   local function need()
      while nbits <= 48 do
         if inpos > inlen then
            inlen = @integer(fill())
            inpos = 1
            if inlen == 0 then
               padding = padding + 1
               if padding > 8 then error('the file is truncated') end
               input[1] = 0
               inlen = 1
            end
         end
         buffer = buffer | (input[inpos] << nbits)
         inpos = inpos + 1
         nbits = nbits + 8
      end
   end

   local function bits(n: integer)
      if nbits < n then need() end
      local value: integer = buffer & ((1 << n) - 1)
      buffer = buffer >> n
      nbits = nbits - n
      return value
   end

   local function symbol(count: integer[], symbols: integer[], fast: integer[])
      if nbits < 15 then need() end
      local entry: integer = fast[(buffer & 1023) + 1]
      if entry ~= 0 then
         local len: integer = entry & 15
         buffer = buffer >> len
         nbits = nbits - len
         return entry >> 4
      end
      local code: integer, first: integer, index: integer = 0, 0, 0
      for len = 1, 15 do
         code = code | (buffer & 1)
         buffer = buffer >> 1
         nbits = nbits - 1
         local c: integer = count[len]
         if code - c < first then return symbols[index + code - first + 1] end
         index = index + c
         first = (first + c) << 1
         code = code << 1
      end
      error('bad compressed data')
   end

   local function put(byte: integer)
      wpos = wpos + 1
      window[wpos] = byte
      if wpos == 65536 then
         flush(1, 65536)
         wpos = 0
      end
   end

   local base = table.intarray(29, 0)
   local extra = table.intarray(29, 0)
   local dbase = table.intarray(30, 0)
   local dextra = table.intarray(30, 0)
   for i = 1, 28 do extra[i] = i <= 8 and 0 or (i - 5) // 4 end
   base[1] = 3
   for i = 2, 28 do base[i] = base[i - 1] + (1 << extra[i - 1]) end
   base[29] = 258
   for i = 1, 30 do dextra[i] = i <= 4 and 0 or (i - 3) // 2 end
   dbase[1] = 1
   for i = 2, 30 do dbase[i] = dbase[i - 1] + (1 << dextra[i - 1]) end

   local function block(lcount: integer[], lsymbols: integer[], lfast: integer[],
                        dcount: integer[], dsymbols: integer[], dfast: integer[])
      while true do
         local sym: integer = @integer(symbol(lcount, lsymbols, lfast))
         if sym < 256 then
            put(sym)
         elseif sym == 256 then
            return
         else
            if sym > 285 then error('bad compressed data') end
            local len: integer = @integer(base[sym - 256] + bits(extra[sym - 256]))
            local d: integer = @integer(symbol(dcount, dsymbols, dfast))
            if d > 29 then error('bad compressed data') end
            local distance: integer = @integer(dbase[d + 1] + bits(dextra[d + 1]))
            for i = 1, len do put(window[(wpos - distance) % 65536 + 1]) end
         end
      end
   end

   local fixed = table.intarray(320, 5)
   for i = 0, 287 do fixed[i + 1] = i < 144 and 8 or i < 256 and 9 or i < 280 and 7 or 8 end
   local order = {16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15}

   local header = bits(16)
   if header & 15 ~= 8 or ((header & 255) << 8 | header >> 8) % 31 ~= 0 then error('not a zlib stream') end
   repeat
      local final, kind = bits(1), bits(2)
      if kind == 0 then
         bits(nbits % 8)
         local len, inverse = bits(16), bits(16)
         if len ~ inverse ~= 65535 then error('bad compressed data') end
         for i = 1, len do put(bits(8)) end
      elseif kind == 1 then
         local a, b, c = huffman(fixed, 1, 288)
         block(a, b, c, huffman(fixed, 289, 30))
      elseif kind == 2 then
         local nlen, ndist, ncode = bits(5) + 257, bits(5) + 1, bits(4) + 4
         local lengths = table.intarray(320, 0)
         for i = 1, ncode do lengths[order[i] + 1] = bits(3) end
         local count, symbols, fast = huffman(lengths, 1, 19)
         lengths = table.intarray(320, 0)
         local i = 1
         while i <= nlen + ndist do
            local sym = symbol(count, symbols, fast)
            if sym < 16 then
               lengths[i] = sym
               i = i + 1
            else
               local value, times = 0, 0
               if sym == 16 then
                  if i == 1 then error('bad compressed data') end
                  value, times = lengths[i - 1], 3 + bits(2)
               elseif sym == 17 then times = 3 + bits(3)
               else times = 11 + bits(7) end
               if i + times > nlen + ndist + 1 then error('bad compressed data') end
               for j = i, i + times - 1 do lengths[j] = value end
               i = i + times
            end
         end
         local a, b, c = huffman(lengths, 1, nlen)
         block(a, b, c, huffman(lengths, nlen + 1, ndist))
      else
         error('bad compressed data')
      end
   until final == 1
   if wpos > 0 then flush(1, wpos) end
   bits(nbits % 8)
   local checksum = 0
   for i = 1, 4 do checksum = checksum << 8 | bits(8) end
   if checksum ~= s2 << 16 | s1 then error('wrong checksum') end
end

-- Reads the arrays in a compressed MATLAB 5 file. Only arrays of bytes are
-- supported. The dimensions are reversed, as MATLAB stores the first one fastest.
local function loadmat(filename)
   local file = assert(io.open(filename, 'rb'))
   local result = {}
   if not (file:read(128) or ''):find('^MATLAB 5%.0') then error('not a MATLAB 5 file') end
   while true do
      local tag = file:read(8)
      if not tag then break end
      local kind, left = string.unpack('<I4I4', tag)
      if kind ~= 15 then error('not a compressed MATLAB file') end
      local function read()
         if left == 0 then return nil end
         local s = file:read(math.min(left, 65536))
         if s then left = left - #s end
         return s
      end

      local start, flat, pos, size = '', nil, 0, 0
      local function write(s)
         if not flat then
            start = start .. s
            if #start < 256 then return end -- the header is shorter
            local at = 9
            local function element()
               local kind, size = string.unpack('<I4I4', start, at)
               local data = at + 8
               if kind > 0xffff then
                  kind, size, data = kind & 0xffff, kind >> 16, at + 4
                  at = at + 8
               else
                  at = data + (size + 7) // 8 * 8
               end
               return kind, size, data
            end
            element() -- flags
            local _, bytes, data = element()
            local dims = {}
            for i = data, data + bytes - 4, 4 do table.insert(dims, 1, (string.unpack('<i4', start, i))) end
            local _, bytes, data = element()
            local name = start:sub(data, data + bytes - 1)
            kind, size, data = element()
            if kind ~= 2 then error('array ' .. name .. ' does not have bytes') end
            result[name] = torch.ByteTensor(torch.LongStorage(dims))
            flat = result[name]:view(-1)
            if flat:size(1) ~= size then error('array ' .. name .. ' has the wrong size') end
            s = start:sub(data)
         end
         local n = math.min(#s, size - pos)
         if n > 0 then
            flat:narrow(1, pos + 1, n):copy(torch.ByteTensor(torch.ByteStorage():string(s:sub(1, n))))
            pos = pos + n
         end
      end
      inflate(read, write)
      if not flat or pos < size then error('the file is truncated') end
   end
   file:close()
   return result
end

local folder = arg[1]
if not folder then
   io.stderr:write('usage: ravi convert_housenumbers.lua <folder> [train] [test] [extra]\n')
   os.exit(1)
end
if ravi.jit() then ravi.auto(true, 1) end
local names = {table.unpack(arg, 2)}
if #names == 0 then names = {'train', 'test'} end
if not paths.dirp(folder .. '/housenumbers') then paths.mkdir(folder .. '/housenumbers') end
for _, name in ipairs(names) do
   local target = folder .. '/housenumbers/' .. name .. '_32x32.t7'
   if paths.filep(target) then
      print('keeping  ' .. target)
   else
      -- X is images x 3 x width x height: the examples swap the last two
      local data = loadmat(folder .. '/' .. name .. '_32x32.mat')
      torch.save(target .. '.tmp', {X = data.X, y = data.y}, 'ascii')
      assert(os.rename(target .. '.tmp', target))
      print(string.format('created  %s (%d images)', target, data.X:size(1)))
   end
end
