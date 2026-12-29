Your personal files are kept in this folder. Updates never overwrite them.

buttons.txt    wheel buttons, written by Setup.cmd
settings.txt   keyboard keys and automatic start, written by Setup.cmd
gauges.txt     gear displays found in the game
starts.csv     log of your measured starts
learned.txt    throttle that held the launch rpm of each car last time; delete it to start again
report.txt     diagnostic report from Setup.cmd
config.lua     optional, your own changes to Scripts\config.lua, for example:

return {
  blink_hz = 0,                          -- "L" does not blink
  cars = {                               -- your cars come before the built-in list
    { match = "impreza", rpm = { asphalt = 5000, gravel = 4700, snow = 4200 }, end_rpm = 6300 },
  },
}
