-- Minimal Windower mock: texts and images record what they are told.
OBJECTS = {}
local function obj(kind, t)
  local o = {kind = kind, _text = (t and t.text) or '', _shown = false, _pos = {0, 0}, _destroyed = false}
  if type(t) == 'string' then o._text = t end
  if type(t) == 'table' and t.pos then o._pos = {t.pos.x, t.pos.y} end
  if type(t) == 'table' and t.color and t.color.alpha then o._alpha = t.color.alpha end
  function o:text(s) if s then self._text = s end return self._text end
  function o:pos(x, y) if x then self._pos = {x, y} end return self._pos[1], self._pos[2] end
  function o:show() self._shown = true end
  function o:hide() self._shown = false end
  function o:size(w, h) self._size = {w, h} end
  function o:color(r, g, b) self._color = {r, g, b} end
  function o:alpha(a) self._alpha = a end
  function o:bold(b) self._bold = b end
  function o:destroy() self._destroyed = true end
  function o:hover(x, y) return self._shown and x >= self._pos[1] and x <= self._pos[1] + 40 and y >= self._pos[2] and y <= self._pos[2] + 12 end
  OBJECTS[#OBJECTS + 1] = o
  return o
end
package.preload['texts'] = function() return {new = function(s, t)
  local o = obj('text', t)
  if type(s) == 'string' then o._text = s end
  return o end} end
package.preload['images'] = function() return {new = function(t) return obj('image', t) end} end
