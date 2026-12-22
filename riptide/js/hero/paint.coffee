# paint: limn's colours. The STEP's own colours are the machine's (the user's). Parts left white (Fusion's default)
# are printed in their PLA-CF green; the bed, the fan box and the LIT carrier are lava grey; engravings are filled
# with paint. Plus the colours of what the page draws itself, and the part-name rules that go with them.

# The user's filaments where the CAD's colour is close but off, measured on photos of the machine against the white paper
# in them (2026-12-02, 12-14; the green, the yellow and the LED bar's lime measured right as they are): [CAD's, real]
SLATE = [136, 148, 187]
PLUM = [168, 127, 168]
MATCH = [
  [[100, 151, 205], SLATE], [[74, 134, 187], SLATE], [[62, 137, 177], SLATE]
  [[167, 123, 205], PLUM], [[183, 152, 217], [184, 150, 184]]
]
AZURE = [98, 150, 232]
BLACK = [44, 44, 48]
RED = [196, 62, 54]
YELLOW = [226, 190, 62]
GLOW = [198, 222, 190]                          # glow-in-the-dark green, by day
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
  [/\/ Cutter Tool v\d/, ALU]                    # the knife itself: aluminium
  # printed again since in other filaments than the CAD's (the user's photos, 12-14)
  [/Plot-Cutter-Tool.*\/ (SOLID006|Cutter-Bracket)$/, RED]      # the knife's holder
  [/Plot-Tool-Dock-Item\d* \/ SOLID\d+$/, AZURE]
  [/\/ ChainLink/, BLACK]
  [/Limn-Tool-Dock-Holder-B|limn-middle-holder/, GREEN]          # the dock's legs
  [/Limn-NFC-Top-Cover$/, BLACK]
  [/Limn-NFC-Rail$/, SLATE]
]
FILLS = [                                       # engravings filled with paint: [part, colour, depth mm]
  [/Composant5/, WHITE, 1.2]
]
MARKS = [                                       # markings (MARK_INK) in a colour of their own; the others: dark
  [/Limn-Tool-Dock-Plate/, WHITE]
  [/Vacuum fan box lid/, MARK]
  [/Limn-Duct-Cover/, GLOW]
  [/Limn-NFC-Rail/, YELLOW]                     # the tag reader's: its rail's hatching, its logo
  [/Limn-NFC-Back/, GLOW]
]
MARK_INK = [1, 2, 3]                            # the model's stand-in for a marking engraved too shallow for an outline
INKS = [[/Micron.*red/i, [204, 26, 31]], [/STABILO.*blue/i, [59, 79, 184]], [/Posca.*teal/i, [31, 138, 138]],   # each
        [/STAEDTLER.*green/i, [13, 140, 69]], [/^Docked: Tool 42:/, [26, 26, 30]],   # its cap's (tools_fc.py); 42:
                                                                                      # the black marker (pcb)
        [/Cutter/, [62, 44, 26]]]                 # the knife: its cut, a dark line in the Kapton
GHOST = /^(plot-toolch-base|plot-rotor-cover)$/
# out of the way while K is shown (kshow: faded out, with the FFC ribbon), K's motor whole behind them: the FFC's
# holder and lid, the coupling's two upper shoulder screws and their magnet stacks (extras)
KSHOW = /^(FFC Holder|FFC Lid)$|AA114 v00[45]\b/
ALU = [196, 199, 206]
NICKEL = [164, 168, 176]                        # nickel-plated magnets
PAPER = [236, 231, 216]                         # a warm card stock, not page white
CLAD_TOP = 0.835                                # a copper clad's face over what it lies on (FR4 0.8 + copper)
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
# the tool camera's boards (camera_board_fc.py's colours): bare FR4, the clad's copper, etched copper, the parts
FR4 = [204, 199, 133]
CLAD_CU = [226, 150, 92]                        # a fresh clad, sanded: lighter than the etched traces
COPPER = [206, 118, 52]
RESIST = [26, 26, 30]                           # the marker's ink (Lumocolor permanent, black)
TIN = [199, 199, 204]
CHIP = [22, 22, 25]
LED_BODY = [242, 242, 235]
PHOSPHOR = [250, 209, 77]
CAP = [184, 148, 102]
FERRITE = [64, 64, 69]
ZERO_PCB = [30, 36, 54]                         # the RP2350-Zero
LENS = [38, 52, 115]
SPOT = [146, 104, 232]                          # what the film points at (the camera tip): the page's violet
KAPTON = [214, 138, 34]                         # polyimide tape, amber, see-through
BLADE_OFF = 0.5                                 # mm the knife's point trails its axis (knife.weigh's tip)
BLADE_DOWN = 0                                  # mm the blade's point below its shank's lowest (the CAD has it)
TAPE = [230, 216, 168]                          # masking tape (the clad held to the sheet)
WIRE_BLACK = [30, 30, 33]                       # the boards' wires: the ribbon, the camera's cable and its cores
WIRE_YELLOW = [232, 200, 52]
WIRE_WHITE = [238, 238, 232]
WIRE_GREEN = [142, 188, 140]
# the load cell: its strain gauges (BF350: polyimide backing, a foil grid, two tabs), lit by the strain they feel
GAUGE = [150, 84, 30]
FOIL = [222, 170, 96]
TENSION = [255, 138, 40]                        # stretched (CELL's warm)
BEND = [72, 132, 255]                           # the cell while it bends
SQUEEZE = [96, 150, 255]                        # compressed
LIT_PX = {touch: [0x91, 0x3A, 0x1B], idle: [0x13, 0x9, 0x5]}   # LIT's status pixel (limn_lit.py LED_TOUCH, LED_IDLE)

module.exports = {GREEN, STEEL, LAVA, WHITE, MARK, KEEP, NOT_PLASTIC, PAINT, FILLS, INKS, GHOST, ALU, NICKEL, PAPER,
  PAPER_T, AIR, LIGHT, CELL, EXTRA_ID, CHROME, LED_ON, SWITCH, ROCKER, RIBBON, RIBBON_RED, CAT6, USBC, FR4, CLAD_CU, COPPER,
  RESIST, TIN, CHIP, LED_BODY, PHOSPHOR, CAP, FERRITE, ZERO_PCB, LENS, SPOT, CLAD_TOP, KAPTON, GAUGE, FOIL, TENSION,
  SQUEEZE, LIT_PX, BLADE_OFF, BLADE_DOWN, BEND, TAPE, KSHOW, MARK_INK, MARKS, MATCH,
  WIRE_BLACK, WIRE_YELLOW, WIRE_WHITE, WIRE_GREEN}
