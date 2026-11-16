local ls = require 'luasnip'
local s = ls.snippet
local f = ls.function_node

return {}, {
  s({ trig = '/date', name = 'Date', dscr = 'Insert current date (YYYY-MM-DD)' }, {
    f(function()
      return os.date '%Y-%m-%d'
    end),
  }),
}
