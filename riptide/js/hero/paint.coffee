# paint: limn's colours. The STEP's own colours are the machine's (the user's). Parts left white (Fusion's default)
# are printed in their PLA-CF green; the bed, the fan box and the LIT carrier are lava grey; engravings are filled
# with paint. Plus the colours of what the page draws itself, and the part-name rules that go with them.

GREEN = [145, 189, 113]                         # the user's PLA-CF green (from their CAD): what was white gets it
STEEL = [176, 178, 184]
LAVA = [78, 82, 88]                             # PLA-CF lava grey: the bed, the fan box, the LIT carrier
WHITE = [236, 234, 226]                         # matte white paint in engravings
MARK = [150, 153, 158]                          # the fan box's painted marking
KEEP = /(^|\/ )PEN |Composant5|A5-Paper-Frame/       # pens and the bed frame keep the STEP's colours
NOT_PLASTIC = new RegExp('SteelRod|[Rr]od\\b|Shaft|[Dd]owel|^Belt|Belt\\d|Belt-Movable|Belt-A|[Bb]lade|Spring|' +
  'Magnet|Bearing|[Pp]ulley|Stepper Motor|Motor Body|^Motor|NEMA|' +
  'Sunon|Fan [0-9]|LM-NP|LED|Led|diffuser|PCB|Board|board|perf|RPi|melzi|USB|Connector|[Ss]witch|[Hh]ose|[Ff]oam|' +
  '[Vv]inyl|[Rr]ubber|MDF|Cutting Mat|FFC Conn|ffc-to-idc|Ref FFC|Chain|Pogo|^Ref |nub|^key|Hirose|copper|' +
  'threaded|Carbon Steel|' +
  'GY-BME|BME280|^Q\\d|Zero PCB|Main PCB')
PAINT = [
  [/Vacuum bed body|Vacuum fan box|Limn-LIT-base/, LAVA]
  [/5mm stepper slider/, STEEL]                 # K's linear micro stepper: stainless, not printed
  [/\/ Cutter Tool v\d/, ALU]                    # the knife's body: aluminium
]
FILLS = [                                       # engravings filled with paint: [part, colour, depth mm]
  [/Composant5/, WHITE, 1.2]
  [/Vacuum fan box lid/, MARK, 1.0]
]
INKS = [[/Micron.*red/i, [196, 44, 44]], [/STABILO.*blue/i, [40, 66, 168]], [/Posca.*teal/i, [20, 132, 130]],
        [/STAEDTLER.*green/i, [36, 136, 70]]]
GHOST = /^(plot-toolch-base|plot-rotor-cover)$/
ALU = [196, 199, 206]
NICKEL = [164, 168, 176]                        # nickel-plated magnets
PAPER = [236, 231, 216]                         # a warm card stock, not page white
PAPER_T = 0.12                                  # the sheet's thickness on the bed, mm (and its depth bias wins over the bed)
AIR = [64, 148, 236]
LIGHT = [255, 244, 210]                         # the tool camera's LEDs
CELL = [255, 138, 40]                           # the load cell feeling a touch
EXTRA_ID = 50000                                # part ids for the extras (below the HAT's 60000)
CHROME = [204, 206, 212]
LED_ON = [126, 236, 146]                        # the power LED
SWITCH = [30, 30, 34]
ROCKER = [56, 56, 62]
RIBBON = [176, 178, 184]                        # the chain's cables: 10-way ribbon (red pin-1 edge), CAT6, USB-C
RIBBON_RED = [196, 52, 48]
CAT6 = [222, 224, 226]
USBC = [34, 34, 38]

module.exports = {GREEN, STEEL, LAVA, WHITE, MARK, KEEP, NOT_PLASTIC, PAINT, FILLS, INKS, GHOST, ALU, NICKEL, PAPER,
  PAPER_T, AIR, LIGHT, CELL, EXTRA_ID, CHROME, LED_ON, SWITCH, ROCKER, RIBBON, RIBBON_RED, CAT6, USBC}
