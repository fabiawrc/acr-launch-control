# Texts of Setup and the helper
$script:Texts = @{
  title = 'Launch Control for Assetto Corsa Rally - Setup'
  blocked = 'The button reader could not be started. An antivirus or a Windows policy is probably blocking it.'
  blockedkeys = 'Wheel buttons are not available. The keyboard keys still work.'
  quick1 = '1/2  LAUNCH CONTROL: press a wheel button, or a keyboard key F1 to F12.  Enter = keep {0}'
  quick2 = '2/2  CHANGE MODE (asphalt / gravel / snow): press a wheel button, or a keyboard key F1 to F12.  Enter = keep {0}'
  launcherkeys = 'Note: keys were changed in ACR Launcher (keys-user.txt). Those win over the keyboard keys chosen here.'
  quickkey = '  Use a wheel button, F1 to F12, or Enter.'
  keyboard = 'keyboard {0}'
  quickpos = '  This one stays pressed (a rotary in a fixed position). Use another button now, the rotary can be set later in Setup.cmd.'
  yn = '[Y/N]'
  devices = 'Devices found:'
  nodevice = 'No wheel or controller found. Connect it and it will be found within 5 seconds.'
  nobuttons = 'buttons: {0}'
  fallback = 'only the first 32 buttons can be read'
  button = '{0}, button {1}'
  launch = 'launch control on/off'
  cycle = 'next mode'
  asphalt = 'mode ASPHALT'
  gravel = 'mode GRAVEL'
  snow = 'mode SNOW'
  presskey = 'Press any key on the keyboard to skip.'
  press = 'Press and release the button for: {0}'
  turnpos = 'Press a button, or turn the rotary to the position for: {0}'
  turnone = 'Press a button, or turn the rotary by one click, for: {0}'
  ok = '  OK: {0}'
  kind_position = 'fixed position'
  kind_pulse = 'short pulse'
  kind_button = 'button'
  used = '  {0} is already used for "{1}". Choose another one.'
  usedenc = '  The rotary sends the same button for every click. Use "one button" in the menu for it, or switch the rotary to fixed positions.'
  isposition = '  This stays pressed, it is a rotary in a fixed position (or the button was held too long).
  Use it for separate modes, or switch the rotary to encoder mode in your wheel. Choose another button.'
  pulsehint = 'Note: these send only a short pulse, so after starting or on a new stage the mode follows the stage until you turn the rotary.
With fixed positions (Fanatec: MPS = CONST) the mode always follows the rotary.'
  another = 'Add another button for the same function (for example on a button box)?'
  modehow = 'How do you want to change the mode (asphalt / gravel / snow)?
  1  one button or encoder: each press selects the next mode
  2  own button or rotary position for each mode
  3  both
  0  keyboard only / no change'
  saved = 'Saved.'
  unchanged = 'No change.'
  autoq = 'Start the helper automatically with the game (small minimised window)?'
  autoon = 'The helper will start with the game.'
  autooff = 'Run "Start helper.cmd" before driving.'
  testintro = 'TEST: press buttons and turn rotaries, every press is shown. End with any key on the keyboard.'
  nofunction = 'no function'
  menu = '  1  Launch control button
  2  Mode buttons (asphalt / gravel / snow)
  3  Test buttons
  4  Keyboard keys
  5  Automatic start
  6  Diagnostic report
  7  Delete all wheel buttons
  0  End'
  choose = 'Your choice: '
  current = 'Current buttons:'
  none = '  none'
  keyintro = 'Choose the number of the function, then press F1 to F12, or Delete to switch the key off. 0 = back.'
  key_launch = 'launch control on/off'
  key_mode = 'next mode'
  key_gauge = 'manual gear display search'
  key_dump = 'details for the log'
  key_test = 'throttle test'
  newkey = 'New key for "{0}": '
  keyused = 'That key is already used.'
  keybad = 'Only F1 to F12 or Delete.'
  restart = 'Restart the game to apply the change.'
  sure = 'Really delete?'
  reportpress = 'For 10 seconds press the buttons that do not work...'
  reportdone = 'Report saved: {0}
It contains your devices, button presses, mod settings and mod lines from UE4SS.log. Read it before you send it to anyone.'
  done = 'Saved. Launch control: {0}. Change mode: {1}.'
  h_running = 'The helper is already running, this window can be closed.'
  h_nobuttons = 'No wheel buttons are set (Setup.cmd), only the keyboard works.'
  h_count = 'Wheel buttons set: {0}'
  h_wait = 'Waiting for the game...'
  h_found = 'Connected to the game.'
  h_end = 'The game has ended.'
}
function T($key) {
  $t = $script:Texts[$key]; if (-not $t) { return $key }
  if ($args.Count) { return ($t -f $args) } else { return $t }
}
