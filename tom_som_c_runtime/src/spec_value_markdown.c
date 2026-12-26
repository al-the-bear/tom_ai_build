/* spec_value_markdown — the canonical form of Markdown inside a value (SOM
 * §11.3); see include/spec_value_markdown.h. Each Dart regular expression is
 * a scanner here, named after it and quoted above it. */
#include "spec_value_markdown.h"

#include <stdlib.h>
#include <string.h>

#include "som_json.h"
#include "som_util.h"
#include "spec_markdown_table.h"
#include "spec_prose_references_internal.h"

/* ---- code points --------------------------------------------------------- */

/* The Unicode letters and numbers (`[\p{L}\p{N}]`), as the Dart SDK's regular
 * expressions read them: inclusive code point ranges, ascending. */
static const unsigned long LN_RANGES[][2] = {
    {0x30, 0x39},       {0x41, 0x5A},       {0x61, 0x7A},
    {0xAA, 0xAA},       {0xB2, 0xB3},       {0xB5, 0xB5},
    {0xB9, 0xBA},       {0xBC, 0xBE},       {0xC0, 0xD6},
    {0xD8, 0xF6},       {0xF8, 0x2C1},      {0x2C6, 0x2D1},
    {0x2E0, 0x2E4},     {0x2EC, 0x2EC},     {0x2EE, 0x2EE},
    {0x370, 0x374},     {0x376, 0x377},     {0x37A, 0x37D},
    {0x37F, 0x37F},     {0x386, 0x386},     {0x388, 0x38A},
    {0x38C, 0x38C},     {0x38E, 0x3A1},     {0x3A3, 0x3F5},
    {0x3F7, 0x481},     {0x48A, 0x52F},     {0x531, 0x556},
    {0x559, 0x559},     {0x560, 0x588},     {0x5D0, 0x5EA},
    {0x5EF, 0x5F2},     {0x620, 0x64A},     {0x660, 0x669},
    {0x66E, 0x66F},     {0x671, 0x6D3},     {0x6D5, 0x6D5},
    {0x6E5, 0x6E6},     {0x6EE, 0x6FC},     {0x6FF, 0x6FF},
    {0x710, 0x710},     {0x712, 0x72F},     {0x74D, 0x7A5},
    {0x7B1, 0x7B1},     {0x7C0, 0x7EA},     {0x7F4, 0x7F5},
    {0x7FA, 0x7FA},     {0x800, 0x815},     {0x81A, 0x81A},
    {0x824, 0x824},     {0x828, 0x828},     {0x840, 0x858},
    {0x860, 0x86A},     {0x870, 0x887},     {0x889, 0x88E},
    {0x8A0, 0x8C9},     {0x904, 0x939},     {0x93D, 0x93D},
    {0x950, 0x950},     {0x958, 0x961},     {0x966, 0x96F},
    {0x971, 0x980},     {0x985, 0x98C},     {0x98F, 0x990},
    {0x993, 0x9A8},     {0x9AA, 0x9B0},     {0x9B2, 0x9B2},
    {0x9B6, 0x9B9},     {0x9BD, 0x9BD},     {0x9CE, 0x9CE},
    {0x9DC, 0x9DD},     {0x9DF, 0x9E1},     {0x9E6, 0x9F1},
    {0x9F4, 0x9F9},     {0x9FC, 0x9FC},     {0xA05, 0xA0A},
    {0xA0F, 0xA10},     {0xA13, 0xA28},     {0xA2A, 0xA30},
    {0xA32, 0xA33},     {0xA35, 0xA36},     {0xA38, 0xA39},
    {0xA59, 0xA5C},     {0xA5E, 0xA5E},     {0xA66, 0xA6F},
    {0xA72, 0xA74},     {0xA85, 0xA8D},     {0xA8F, 0xA91},
    {0xA93, 0xAA8},     {0xAAA, 0xAB0},     {0xAB2, 0xAB3},
    {0xAB5, 0xAB9},     {0xABD, 0xABD},     {0xAD0, 0xAD0},
    {0xAE0, 0xAE1},     {0xAE6, 0xAEF},     {0xAF9, 0xAF9},
    {0xB05, 0xB0C},     {0xB0F, 0xB10},     {0xB13, 0xB28},
    {0xB2A, 0xB30},     {0xB32, 0xB33},     {0xB35, 0xB39},
    {0xB3D, 0xB3D},     {0xB5C, 0xB5D},     {0xB5F, 0xB61},
    {0xB66, 0xB6F},     {0xB71, 0xB77},     {0xB83, 0xB83},
    {0xB85, 0xB8A},     {0xB8E, 0xB90},     {0xB92, 0xB95},
    {0xB99, 0xB9A},     {0xB9C, 0xB9C},     {0xB9E, 0xB9F},
    {0xBA3, 0xBA4},     {0xBA8, 0xBAA},     {0xBAE, 0xBB9},
    {0xBD0, 0xBD0},     {0xBE6, 0xBF2},     {0xC05, 0xC0C},
    {0xC0E, 0xC10},     {0xC12, 0xC28},     {0xC2A, 0xC39},
    {0xC3D, 0xC3D},     {0xC58, 0xC5A},     {0xC5D, 0xC5D},
    {0xC60, 0xC61},     {0xC66, 0xC6F},     {0xC78, 0xC7E},
    {0xC80, 0xC80},     {0xC85, 0xC8C},     {0xC8E, 0xC90},
    {0xC92, 0xCA8},     {0xCAA, 0xCB3},     {0xCB5, 0xCB9},
    {0xCBD, 0xCBD},     {0xCDD, 0xCDE},     {0xCE0, 0xCE1},
    {0xCE6, 0xCEF},     {0xCF1, 0xCF2},     {0xD04, 0xD0C},
    {0xD0E, 0xD10},     {0xD12, 0xD3A},     {0xD3D, 0xD3D},
    {0xD4E, 0xD4E},     {0xD54, 0xD56},     {0xD58, 0xD61},
    {0xD66, 0xD78},     {0xD7A, 0xD7F},     {0xD85, 0xD96},
    {0xD9A, 0xDB1},     {0xDB3, 0xDBB},     {0xDBD, 0xDBD},
    {0xDC0, 0xDC6},     {0xDE6, 0xDEF},     {0xE01, 0xE30},
    {0xE32, 0xE33},     {0xE40, 0xE46},     {0xE50, 0xE59},
    {0xE81, 0xE82},     {0xE84, 0xE84},     {0xE86, 0xE8A},
    {0xE8C, 0xEA3},     {0xEA5, 0xEA5},     {0xEA7, 0xEB0},
    {0xEB2, 0xEB3},     {0xEBD, 0xEBD},     {0xEC0, 0xEC4},
    {0xEC6, 0xEC6},     {0xED0, 0xED9},     {0xEDC, 0xEDF},
    {0xF00, 0xF00},     {0xF20, 0xF33},     {0xF40, 0xF47},
    {0xF49, 0xF6C},     {0xF88, 0xF8C},     {0x1000, 0x102A},
    {0x103F, 0x1049},   {0x1050, 0x1055},   {0x105A, 0x105D},
    {0x1061, 0x1061},   {0x1065, 0x1066},   {0x106E, 0x1070},
    {0x1075, 0x1081},   {0x108E, 0x108E},   {0x1090, 0x1099},
    {0x10A0, 0x10C5},   {0x10C7, 0x10C7},   {0x10CD, 0x10CD},
    {0x10D0, 0x10FA},   {0x10FC, 0x1248},   {0x124A, 0x124D},
    {0x1250, 0x1256},   {0x1258, 0x1258},   {0x125A, 0x125D},
    {0x1260, 0x1288},   {0x128A, 0x128D},   {0x1290, 0x12B0},
    {0x12B2, 0x12B5},   {0x12B8, 0x12BE},   {0x12C0, 0x12C0},
    {0x12C2, 0x12C5},   {0x12C8, 0x12D6},   {0x12D8, 0x1310},
    {0x1312, 0x1315},   {0x1318, 0x135A},   {0x1369, 0x137C},
    {0x1380, 0x138F},   {0x13A0, 0x13F5},   {0x13F8, 0x13FD},
    {0x1401, 0x166C},   {0x166F, 0x167F},   {0x1681, 0x169A},
    {0x16A0, 0x16EA},   {0x16EE, 0x16F8},   {0x1700, 0x1711},
    {0x171F, 0x1731},   {0x1740, 0x1751},   {0x1760, 0x176C},
    {0x176E, 0x1770},   {0x1780, 0x17B3},   {0x17D7, 0x17D7},
    {0x17DC, 0x17DC},   {0x17E0, 0x17E9},   {0x17F0, 0x17F9},
    {0x1810, 0x1819},   {0x1820, 0x1878},   {0x1880, 0x1884},
    {0x1887, 0x18A8},   {0x18AA, 0x18AA},   {0x18B0, 0x18F5},
    {0x1900, 0x191E},   {0x1946, 0x196D},   {0x1970, 0x1974},
    {0x1980, 0x19AB},   {0x19B0, 0x19C9},   {0x19D0, 0x19DA},
    {0x1A00, 0x1A16},   {0x1A20, 0x1A54},   {0x1A80, 0x1A89},
    {0x1A90, 0x1A99},   {0x1AA7, 0x1AA7},   {0x1B05, 0x1B33},
    {0x1B45, 0x1B4C},   {0x1B50, 0x1B59},   {0x1B83, 0x1BA0},
    {0x1BAE, 0x1BE5},   {0x1C00, 0x1C23},   {0x1C40, 0x1C49},
    {0x1C4D, 0x1C7D},   {0x1C80, 0x1C8A},   {0x1C90, 0x1CBA},
    {0x1CBD, 0x1CBF},   {0x1CE9, 0x1CEC},   {0x1CEE, 0x1CF3},
    {0x1CF5, 0x1CF6},   {0x1CFA, 0x1CFA},   {0x1D00, 0x1DBF},
    {0x1E00, 0x1F15},   {0x1F18, 0x1F1D},   {0x1F20, 0x1F45},
    {0x1F48, 0x1F4D},   {0x1F50, 0x1F57},   {0x1F59, 0x1F59},
    {0x1F5B, 0x1F5B},   {0x1F5D, 0x1F5D},   {0x1F5F, 0x1F7D},
    {0x1F80, 0x1FB4},   {0x1FB6, 0x1FBC},   {0x1FBE, 0x1FBE},
    {0x1FC2, 0x1FC4},   {0x1FC6, 0x1FCC},   {0x1FD0, 0x1FD3},
    {0x1FD6, 0x1FDB},   {0x1FE0, 0x1FEC},   {0x1FF2, 0x1FF4},
    {0x1FF6, 0x1FFC},   {0x2070, 0x2071},   {0x2074, 0x2079},
    {0x207F, 0x2089},   {0x2090, 0x209C},   {0x2102, 0x2102},
    {0x2107, 0x2107},   {0x210A, 0x2113},   {0x2115, 0x2115},
    {0x2119, 0x211D},   {0x2124, 0x2124},   {0x2126, 0x2126},
    {0x2128, 0x2128},   {0x212A, 0x212D},   {0x212F, 0x2139},
    {0x213C, 0x213F},   {0x2145, 0x2149},   {0x214E, 0x214E},
    {0x2150, 0x2189},   {0x2460, 0x249B},   {0x24EA, 0x24FF},
    {0x2776, 0x2793},   {0x2C00, 0x2CE4},   {0x2CEB, 0x2CEE},
    {0x2CF2, 0x2CF3},   {0x2CFD, 0x2CFD},   {0x2D00, 0x2D25},
    {0x2D27, 0x2D27},   {0x2D2D, 0x2D2D},   {0x2D30, 0x2D67},
    {0x2D6F, 0x2D6F},   {0x2D80, 0x2D96},   {0x2DA0, 0x2DA6},
    {0x2DA8, 0x2DAE},   {0x2DB0, 0x2DB6},   {0x2DB8, 0x2DBE},
    {0x2DC0, 0x2DC6},   {0x2DC8, 0x2DCE},   {0x2DD0, 0x2DD6},
    {0x2DD8, 0x2DDE},   {0x2E2F, 0x2E2F},   {0x3005, 0x3007},
    {0x3021, 0x3029},   {0x3031, 0x3035},   {0x3038, 0x303C},
    {0x3041, 0x3096},   {0x309D, 0x309F},   {0x30A1, 0x30FA},
    {0x30FC, 0x30FF},   {0x3105, 0x312F},   {0x3131, 0x318E},
    {0x3192, 0x3195},   {0x31A0, 0x31BF},   {0x31F0, 0x31FF},
    {0x3220, 0x3229},   {0x3248, 0x324F},   {0x3251, 0x325F},
    {0x3280, 0x3289},   {0x32B1, 0x32BF},   {0x3400, 0x4DBF},
    {0x4E00, 0xA48C},   {0xA4D0, 0xA4FD},   {0xA500, 0xA60C},
    {0xA610, 0xA62B},   {0xA640, 0xA66E},   {0xA67F, 0xA69D},
    {0xA6A0, 0xA6EF},   {0xA717, 0xA71F},   {0xA722, 0xA788},
    {0xA78B, 0xA7CD},   {0xA7D0, 0xA7D1},   {0xA7D3, 0xA7D3},
    {0xA7D5, 0xA7DC},   {0xA7F2, 0xA801},   {0xA803, 0xA805},
    {0xA807, 0xA80A},   {0xA80C, 0xA822},   {0xA830, 0xA835},
    {0xA840, 0xA873},   {0xA882, 0xA8B3},   {0xA8D0, 0xA8D9},
    {0xA8F2, 0xA8F7},   {0xA8FB, 0xA8FB},   {0xA8FD, 0xA8FE},
    {0xA900, 0xA925},   {0xA930, 0xA946},   {0xA960, 0xA97C},
    {0xA984, 0xA9B2},   {0xA9CF, 0xA9D9},   {0xA9E0, 0xA9E4},
    {0xA9E6, 0xA9FE},   {0xAA00, 0xAA28},   {0xAA40, 0xAA42},
    {0xAA44, 0xAA4B},   {0xAA50, 0xAA59},   {0xAA60, 0xAA76},
    {0xAA7A, 0xAA7A},   {0xAA7E, 0xAAAF},   {0xAAB1, 0xAAB1},
    {0xAAB5, 0xAAB6},   {0xAAB9, 0xAABD},   {0xAAC0, 0xAAC0},
    {0xAAC2, 0xAAC2},   {0xAADB, 0xAADD},   {0xAAE0, 0xAAEA},
    {0xAAF2, 0xAAF4},   {0xAB01, 0xAB06},   {0xAB09, 0xAB0E},
    {0xAB11, 0xAB16},   {0xAB20, 0xAB26},   {0xAB28, 0xAB2E},
    {0xAB30, 0xAB5A},   {0xAB5C, 0xAB69},   {0xAB70, 0xABE2},
    {0xABF0, 0xABF9},   {0xAC00, 0xD7A3},   {0xD7B0, 0xD7C6},
    {0xD7CB, 0xD7FB},   {0xF900, 0xFA6D},   {0xFA70, 0xFAD9},
    {0xFB00, 0xFB06},   {0xFB13, 0xFB17},   {0xFB1D, 0xFB1D},
    {0xFB1F, 0xFB28},   {0xFB2A, 0xFB36},   {0xFB38, 0xFB3C},
    {0xFB3E, 0xFB3E},   {0xFB40, 0xFB41},   {0xFB43, 0xFB44},
    {0xFB46, 0xFBB1},   {0xFBD3, 0xFD3D},   {0xFD50, 0xFD8F},
    {0xFD92, 0xFDC7},   {0xFDF0, 0xFDFB},   {0xFE70, 0xFE74},
    {0xFE76, 0xFEFC},   {0xFF10, 0xFF19},   {0xFF21, 0xFF3A},
    {0xFF41, 0xFF5A},   {0xFF66, 0xFFBE},   {0xFFC2, 0xFFC7},
    {0xFFCA, 0xFFCF},   {0xFFD2, 0xFFD7},   {0xFFDA, 0xFFDC},
    {0x10000, 0x1000B}, {0x1000D, 0x10026}, {0x10028, 0x1003A},
    {0x1003C, 0x1003D}, {0x1003F, 0x1004D}, {0x10050, 0x1005D},
    {0x10080, 0x100FA}, {0x10107, 0x10133}, {0x10140, 0x10178},
    {0x1018A, 0x1018B}, {0x10280, 0x1029C}, {0x102A0, 0x102D0},
    {0x102E1, 0x102FB}, {0x10300, 0x10323}, {0x1032D, 0x1034A},
    {0x10350, 0x10375}, {0x10380, 0x1039D}, {0x103A0, 0x103C3},
    {0x103C8, 0x103CF}, {0x103D1, 0x103D5}, {0x10400, 0x1049D},
    {0x104A0, 0x104A9}, {0x104B0, 0x104D3}, {0x104D8, 0x104FB},
    {0x10500, 0x10527}, {0x10530, 0x10563}, {0x10570, 0x1057A},
    {0x1057C, 0x1058A}, {0x1058C, 0x10592}, {0x10594, 0x10595},
    {0x10597, 0x105A1}, {0x105A3, 0x105B1}, {0x105B3, 0x105B9},
    {0x105BB, 0x105BC}, {0x105C0, 0x105F3}, {0x10600, 0x10736},
    {0x10740, 0x10755}, {0x10760, 0x10767}, {0x10780, 0x10785},
    {0x10787, 0x107B0}, {0x107B2, 0x107BA}, {0x10800, 0x10805},
    {0x10808, 0x10808}, {0x1080A, 0x10835}, {0x10837, 0x10838},
    {0x1083C, 0x1083C}, {0x1083F, 0x10855}, {0x10858, 0x10876},
    {0x10879, 0x1089E}, {0x108A7, 0x108AF}, {0x108E0, 0x108F2},
    {0x108F4, 0x108F5}, {0x108FB, 0x1091B}, {0x10920, 0x10939},
    {0x10980, 0x109B7}, {0x109BC, 0x109CF}, {0x109D2, 0x10A00},
    {0x10A10, 0x10A13}, {0x10A15, 0x10A17}, {0x10A19, 0x10A35},
    {0x10A40, 0x10A48}, {0x10A60, 0x10A7E}, {0x10A80, 0x10A9F},
    {0x10AC0, 0x10AC7}, {0x10AC9, 0x10AE4}, {0x10AEB, 0x10AEF},
    {0x10B00, 0x10B35}, {0x10B40, 0x10B55}, {0x10B58, 0x10B72},
    {0x10B78, 0x10B91}, {0x10BA9, 0x10BAF}, {0x10C00, 0x10C48},
    {0x10C80, 0x10CB2}, {0x10CC0, 0x10CF2}, {0x10CFA, 0x10D23},
    {0x10D30, 0x10D39}, {0x10D40, 0x10D65}, {0x10D6F, 0x10D85},
    {0x10E60, 0x10E7E}, {0x10E80, 0x10EA9}, {0x10EB0, 0x10EB1},
    {0x10EC2, 0x10EC4}, {0x10F00, 0x10F27}, {0x10F30, 0x10F45},
    {0x10F51, 0x10F54}, {0x10F70, 0x10F81}, {0x10FB0, 0x10FCB},
    {0x10FE0, 0x10FF6}, {0x11003, 0x11037}, {0x11052, 0x1106F},
    {0x11071, 0x11072}, {0x11075, 0x11075}, {0x11083, 0x110AF},
    {0x110D0, 0x110E8}, {0x110F0, 0x110F9}, {0x11103, 0x11126},
    {0x11136, 0x1113F}, {0x11144, 0x11144}, {0x11147, 0x11147},
    {0x11150, 0x11172}, {0x11176, 0x11176}, {0x11183, 0x111B2},
    {0x111C1, 0x111C4}, {0x111D0, 0x111DA}, {0x111DC, 0x111DC},
    {0x111E1, 0x111F4}, {0x11200, 0x11211}, {0x11213, 0x1122B},
    {0x1123F, 0x11240}, {0x11280, 0x11286}, {0x11288, 0x11288},
    {0x1128A, 0x1128D}, {0x1128F, 0x1129D}, {0x1129F, 0x112A8},
    {0x112B0, 0x112DE}, {0x112F0, 0x112F9}, {0x11305, 0x1130C},
    {0x1130F, 0x11310}, {0x11313, 0x11328}, {0x1132A, 0x11330},
    {0x11332, 0x11333}, {0x11335, 0x11339}, {0x1133D, 0x1133D},
    {0x11350, 0x11350}, {0x1135D, 0x11361}, {0x11380, 0x11389},
    {0x1138B, 0x1138B}, {0x1138E, 0x1138E}, {0x11390, 0x113B5},
    {0x113B7, 0x113B7}, {0x113D1, 0x113D1}, {0x113D3, 0x113D3},
    {0x11400, 0x11434}, {0x11447, 0x1144A}, {0x11450, 0x11459},
    {0x1145F, 0x11461}, {0x11480, 0x114AF}, {0x114C4, 0x114C5},
    {0x114C7, 0x114C7}, {0x114D0, 0x114D9}, {0x11580, 0x115AE},
    {0x115D8, 0x115DB}, {0x11600, 0x1162F}, {0x11644, 0x11644},
    {0x11650, 0x11659}, {0x11680, 0x116AA}, {0x116B8, 0x116B8},
    {0x116C0, 0x116C9}, {0x116D0, 0x116E3}, {0x11700, 0x1171A},
    {0x11730, 0x1173B}, {0x11740, 0x11746}, {0x11800, 0x1182B},
    {0x118A0, 0x118F2}, {0x118FF, 0x11906}, {0x11909, 0x11909},
    {0x1190C, 0x11913}, {0x11915, 0x11916}, {0x11918, 0x1192F},
    {0x1193F, 0x1193F}, {0x11941, 0x11941}, {0x11950, 0x11959},
    {0x119A0, 0x119A7}, {0x119AA, 0x119D0}, {0x119E1, 0x119E1},
    {0x119E3, 0x119E3}, {0x11A00, 0x11A00}, {0x11A0B, 0x11A32},
    {0x11A3A, 0x11A3A}, {0x11A50, 0x11A50}, {0x11A5C, 0x11A89},
    {0x11A9D, 0x11A9D}, {0x11AB0, 0x11AF8}, {0x11BC0, 0x11BE0},
    {0x11BF0, 0x11BF9}, {0x11C00, 0x11C08}, {0x11C0A, 0x11C2E},
    {0x11C40, 0x11C40}, {0x11C50, 0x11C6C}, {0x11C72, 0x11C8F},
    {0x11D00, 0x11D06}, {0x11D08, 0x11D09}, {0x11D0B, 0x11D30},
    {0x11D46, 0x11D46}, {0x11D50, 0x11D59}, {0x11D60, 0x11D65},
    {0x11D67, 0x11D68}, {0x11D6A, 0x11D89}, {0x11D98, 0x11D98},
    {0x11DA0, 0x11DA9}, {0x11EE0, 0x11EF2}, {0x11F02, 0x11F02},
    {0x11F04, 0x11F10}, {0x11F12, 0x11F33}, {0x11F50, 0x11F59},
    {0x11FB0, 0x11FB0}, {0x11FC0, 0x11FD4}, {0x12000, 0x12399},
    {0x12400, 0x1246E}, {0x12480, 0x12543}, {0x12F90, 0x12FF0},
    {0x13000, 0x1342F}, {0x13441, 0x13446}, {0x13460, 0x143FA},
    {0x14400, 0x14646}, {0x16100, 0x1611D}, {0x16130, 0x16139},
    {0x16800, 0x16A38}, {0x16A40, 0x16A5E}, {0x16A60, 0x16A69},
    {0x16A70, 0x16ABE}, {0x16AC0, 0x16AC9}, {0x16AD0, 0x16AED},
    {0x16B00, 0x16B2F}, {0x16B40, 0x16B43}, {0x16B50, 0x16B59},
    {0x16B5B, 0x16B61}, {0x16B63, 0x16B77}, {0x16B7D, 0x16B8F},
    {0x16D40, 0x16D6C}, {0x16D70, 0x16D79}, {0x16E40, 0x16E96},
    {0x16F00, 0x16F4A}, {0x16F50, 0x16F50}, {0x16F93, 0x16F9F},
    {0x16FE0, 0x16FE1}, {0x16FE3, 0x16FE3}, {0x17000, 0x187F7},
    {0x18800, 0x18CD5}, {0x18CFF, 0x18D08}, {0x1AFF0, 0x1AFF3},
    {0x1AFF5, 0x1AFFB}, {0x1AFFD, 0x1AFFE}, {0x1B000, 0x1B122},
    {0x1B132, 0x1B132}, {0x1B150, 0x1B152}, {0x1B155, 0x1B155},
    {0x1B164, 0x1B167}, {0x1B170, 0x1B2FB}, {0x1BC00, 0x1BC6A},
    {0x1BC70, 0x1BC7C}, {0x1BC80, 0x1BC88}, {0x1BC90, 0x1BC99},
    {0x1CCF0, 0x1CCF9}, {0x1D2C0, 0x1D2D3}, {0x1D2E0, 0x1D2F3},
    {0x1D360, 0x1D378}, {0x1D400, 0x1D454}, {0x1D456, 0x1D49C},
    {0x1D49E, 0x1D49F}, {0x1D4A2, 0x1D4A2}, {0x1D4A5, 0x1D4A6},
    {0x1D4A9, 0x1D4AC}, {0x1D4AE, 0x1D4B9}, {0x1D4BB, 0x1D4BB},
    {0x1D4BD, 0x1D4C3}, {0x1D4C5, 0x1D505}, {0x1D507, 0x1D50A},
    {0x1D50D, 0x1D514}, {0x1D516, 0x1D51C}, {0x1D51E, 0x1D539},
    {0x1D53B, 0x1D53E}, {0x1D540, 0x1D544}, {0x1D546, 0x1D546},
    {0x1D54A, 0x1D550}, {0x1D552, 0x1D6A5}, {0x1D6A8, 0x1D6C0},
    {0x1D6C2, 0x1D6DA}, {0x1D6DC, 0x1D6FA}, {0x1D6FC, 0x1D714},
    {0x1D716, 0x1D734}, {0x1D736, 0x1D74E}, {0x1D750, 0x1D76E},
    {0x1D770, 0x1D788}, {0x1D78A, 0x1D7A8}, {0x1D7AA, 0x1D7C2},
    {0x1D7C4, 0x1D7CB}, {0x1D7CE, 0x1D7FF}, {0x1DF00, 0x1DF1E},
    {0x1DF25, 0x1DF2A}, {0x1E030, 0x1E06D}, {0x1E100, 0x1E12C},
    {0x1E137, 0x1E13D}, {0x1E140, 0x1E149}, {0x1E14E, 0x1E14E},
    {0x1E290, 0x1E2AD}, {0x1E2C0, 0x1E2EB}, {0x1E2F0, 0x1E2F9},
    {0x1E4D0, 0x1E4EB}, {0x1E4F0, 0x1E4F9}, {0x1E5D0, 0x1E5ED},
    {0x1E5F0, 0x1E5FA}, {0x1E7E0, 0x1E7E6}, {0x1E7E8, 0x1E7EB},
    {0x1E7ED, 0x1E7EE}, {0x1E7F0, 0x1E7FE}, {0x1E800, 0x1E8C4},
    {0x1E8C7, 0x1E8CF}, {0x1E900, 0x1E943}, {0x1E94B, 0x1E94B},
    {0x1E950, 0x1E959}, {0x1EC71, 0x1ECAB}, {0x1ECAD, 0x1ECAF},
    {0x1ECB1, 0x1ECB4}, {0x1ED01, 0x1ED2D}, {0x1ED2F, 0x1ED3D},
    {0x1EE00, 0x1EE03}, {0x1EE05, 0x1EE1F}, {0x1EE21, 0x1EE22},
    {0x1EE24, 0x1EE24}, {0x1EE27, 0x1EE27}, {0x1EE29, 0x1EE32},
    {0x1EE34, 0x1EE37}, {0x1EE39, 0x1EE39}, {0x1EE3B, 0x1EE3B},
    {0x1EE42, 0x1EE42}, {0x1EE47, 0x1EE47}, {0x1EE49, 0x1EE49},
    {0x1EE4B, 0x1EE4B}, {0x1EE4D, 0x1EE4F}, {0x1EE51, 0x1EE52},
    {0x1EE54, 0x1EE54}, {0x1EE57, 0x1EE57}, {0x1EE59, 0x1EE59},
    {0x1EE5B, 0x1EE5B}, {0x1EE5D, 0x1EE5D}, {0x1EE5F, 0x1EE5F},
    {0x1EE61, 0x1EE62}, {0x1EE64, 0x1EE64}, {0x1EE67, 0x1EE6A},
    {0x1EE6C, 0x1EE72}, {0x1EE74, 0x1EE77}, {0x1EE79, 0x1EE7C},
    {0x1EE7E, 0x1EE7E}, {0x1EE80, 0x1EE89}, {0x1EE8B, 0x1EE9B},
    {0x1EEA1, 0x1EEA3}, {0x1EEA5, 0x1EEA9}, {0x1EEAB, 0x1EEBB},
    {0x1F100, 0x1F10C}, {0x1FBF0, 0x1FBF9}, {0x20000, 0x2A6DF},
    {0x2A700, 0x2B739}, {0x2B740, 0x2B81D}, {0x2B820, 0x2CEA1},
    {0x2CEB0, 0x2EBE0}, {0x2EBF0, 0x2EE5D}, {0x2F800, 0x2FA1D},
    {0x30000, 0x3134A}, {0x31350, 0x323AF},
};

static int is_ln(unsigned long c) {
  size_t lo = 0, hi = sizeof(LN_RANGES) / sizeof(LN_RANGES[0]);
  while (lo < hi) {
    size_t mid = (lo + hi) / 2;
    if (c < LN_RANGES[mid][0])
      hi = mid;
    else if (c > LN_RANGES[mid][1])
      lo = mid + 1;
    else
      return 1;
  }
  return 0;
}

/* JavaScript's `\s` (Dart's regular expressions). */
static int js_ws(unsigned long c) {
  return (c >= 0x09 && c <= 0x0D) || c == 0x20 || c == 0xA0 || c == 0x1680 ||
         (c >= 0x2000 && c <= 0x200A) || c == 0x2028 || c == 0x2029 ||
         c == 0x202F || c == 0x205F || c == 0x3000 || c == 0xFEFF;
}

/* The white space Dart's `String.trim` removes. */
static int dart_ws(unsigned long c) { return js_ws(c) || c == 0x85; }

/* The code point at `s[i]` (`i < len`), its byte length in `*n`. Malformed
 * bytes read as themselves, one byte at a time. */
static unsigned long cp_at(const char *s, size_t len, size_t i, size_t *n) {
  const unsigned char *p = (const unsigned char *)s + i;
  size_t left = len - i;
  unsigned long c = p[0];
  *n = 1;
  if (c >= 0xF0 && c < 0xF8 && left >= 4 && (p[1] & 0xC0) == 0x80 &&
      (p[2] & 0xC0) == 0x80 && (p[3] & 0xC0) == 0x80) {
    c = ((c & 0x07UL) << 18) | ((p[1] & 0x3FUL) << 12) |
        ((p[2] & 0x3FUL) << 6) | (p[3] & 0x3FUL);
    *n = 4;
  } else if (c >= 0xE0 && c < 0xF0 && left >= 3 && (p[1] & 0xC0) == 0x80 &&
             (p[2] & 0xC0) == 0x80) {
    c = ((c & 0x0FUL) << 12) | ((p[1] & 0x3FUL) << 6) | (p[2] & 0x3FUL);
    *n = 3;
  } else if (c >= 0xC0 && c < 0xE0 && left >= 2 && (p[1] & 0xC0) == 0x80) {
    c = ((c & 0x1FUL) << 6) | (p[1] & 0x3FUL);
    *n = 2;
  }
  return c;
}

/* The code point that ends at `s[i]` (`i > 0`). */
static unsigned long cp_before(const char *s, size_t len, size_t i) {
  size_t st = i - 1;
  size_t back = 0;
  while (st > 0 && back < 3 && (((unsigned char)s[st]) & 0xC0) == 0x80) {
    st--;
    back++;
  }
  size_t n;
  unsigned long c = cp_at(s, len, st, &n);
  if (st + n != i)
    return (unsigned char)s[i - 1];
  return c;
}

/* `s[0, len)` trimmed of Dart white space: the bounds in `*b`, `*e`. */
static void trim_bounds(const char *s, size_t len, size_t *b, size_t *e) {
  size_t i = 0, first = 0, last = 0;
  int any = 0;
  while (i < len) {
    size_t n;
    unsigned long c = cp_at(s, len, i, &n);
    if (!dart_ws(c)) {
      if (!any)
        first = i;
      any = 1;
      last = i + n;
    }
    i += n;
  }
  *b = any ? first : 0;
  *e = any ? last : 0;
}

/* `s.trim()`, Dart semantics. Owned. */
static char *trim_dup(const char *s) {
  size_t b, e;
  trim_bounds(s, strlen(s), &b, &e);
  return som_strdup_n(s + b, e - b);
}

/* Whether `s` is empty after `trim()`. */
static int blank(const char *s) {
  size_t b, e;
  trim_bounds(s, strlen(s), &b, &e);
  return b == e;
}

static int starts_with(const char *s, const char *p) {
  return strncmp(s, p, strlen(p)) == 0;
}

/* The first `needle` in `s[from, len)`, or `len` when none. */
static size_t find_sub(const char *s, size_t len, size_t from,
                       const char *needle) {
  if (from > len)
    return len;
  const char *hit = strstr(s + from, needle);
  return hit == NULL ? len : (size_t)(hit - s);
}

/* `s.split('\n')` into `out` (initialised by the callee). */
static void split_lines(const char *s, SomStrList *out) {
  som_strlist_init(out);
  const char *st = s;
  for (const char *p = s;; p++) {
    if (*p == '\n' || *p == '\0') {
      som_strlist_push(out, som_strdup_n(st, (size_t)(p - st)));
      if (*p == '\0')
        break;
      st = p + 1;
    }
  }
}

/* ---- matches and the replace driver --------------------------------------
 */

/* One match: its bounds and up to two groups (bounds into the input). */
typedef struct {
  size_t st, en;
  size_t g1s, g1e, g2s, g2e;
} Match;

/* The leftmost match in `s[from, len)`; 0 when none. */
typedef int (*Finder)(const char *s, size_t len, size_t from, Match *m);

/* Writes the replacement of `m` (of `s`) to `out`. */
typedef void (*Emit)(SomBuf *out, const char *s, const Match *m, void *ctx);

/* `s` (consumed) with every match of `find` replaced by what `emit` writes,
 * matches searched left to right after the previous one. Owned. */
static char *replace_all(char *s, Finder find, Emit emit, void *ctx) {
  size_t len = strlen(s);
  SomBuf b;
  som_buf_init(&b);
  size_t pos = 0;
  Match m;
  while (pos <= len && find(s, len, pos, &m)) {
    som_buf_putn(&b, s + pos, m.st - pos);
    emit(&b, s, &m, ctx);
    pos = m.en;
  }
  if (pos < len)
    som_buf_putn(&b, s + pos, len - pos);
  free(s);
  return som_buf_take(&b);
}

/* ---- masks ---------------------------------------------------------------
 */

/* U+E000 and U+E001, the masked part's delimiters, in UTF-8. */
#define MASK_OPEN "\xEE\x80\x80"
#define MASK_CLOSE "\xEE\x80\x81"

typedef struct {
  SomStrList parts;
} Masks;

/* Appends the placeholder of `s[0, n)` (a new masked part) to `out`. */
static void mask_put(Masks *m, SomBuf *out, const char *s, size_t n) {
  som_strlist_push(&m->parts, som_strdup_n(s, n));
  som_buf_puts(out, MASK_OPEN);
  som_buf_puti(out, (long long)m->parts.len - 1);
  som_buf_puts(out, MASK_CLOSE);
}

static void emit_mask(SomBuf *out, const char *s, const Match *m, void *ctx) {
  mask_put((Masks *)ctx, out, s + m->st, m->en - m->st);
}

/* `s` (consumed) with every match of `find` masked. Owned. */
static char *mask_all(Masks *m, char *s, Finder find) {
  return replace_all(s, find, emit_mask, m);
}

/* `(\d+)`. */
static int find_placeholder(const char *s, size_t len, size_t from, Match *m) {
  for (size_t i = find_sub(s, len, from, MASK_OPEN); i < len;
       i = find_sub(s, len, i + 1, MASK_OPEN)) {
    size_t k = i + 3;
    while (k < len && s[k] >= '0' && s[k] <= '9')
      k++;
    if (k > i + 3 && strncmp(s + k, MASK_CLOSE, 3) == 0) {
      m->st = i;
      m->en = k + 3;
      m->g1s = i + 3;
      m->g1e = k;
      return 1;
    }
  }
  return 0;
}

static void emit_restore(SomBuf *out, const char *s, const Match *m,
                         void *ctx) {
  Masks *ms = (Masks *)ctx;
  size_t index = 0;
  for (size_t i = m->g1s; i < m->g1e && index <= ms->parts.len; i++)
    index = index * 10 + (size_t)(s[i] - '0');
  if (index < ms->parts.len)
    som_buf_puts(out, ms->parts.items[index]);
  else
    som_buf_putn(out, s + m->st, m->en - m->st);
}

/* `s` (consumed) with every masked part put back, until none is left. */
static char *mask_restore(Masks *m, char *s) {
  for (;;) {
    Match x;
    if (!find_placeholder(s, strlen(s), 0, &x))
      return s;
    char *before = som_strdup(s);
    s = replace_all(s, find_placeholder, emit_restore, m);
    int same = strcmp(before, s) == 0;
    free(before);
    if (same)
      return s;
  }
}

/* ---- the inline patterns -------------------------------------------------
 */

/* `\\[!-/:-@\[-`{-~]`: a backslash escape. */
static int find_escape(const char *s, size_t len, size_t from, Match *m) {
  for (size_t i = from; i + 1 < len; i++) {
    if (s[i] != '\\')
      continue;
    char c = s[i + 1];
    if ((c >= '!' && c <= '/') || (c >= ':' && c <= '@') ||
        (c >= '[' && c <= '`') || (c >= '{' && c <= '~')) {
      m->st = i;
      m->en = i + 2;
      return 1;
    }
  }
  return 0;
}

/* `<open>[\s\S]*?<close>` (both three bytes). */
static int find_delimited(const char *s, size_t len, size_t from,
                          const char *open, const char *close, Match *m) {
  size_t i = find_sub(s, len, from, open);
  if (i >= len)
    return 0;
  size_t k = find_sub(s, len, i + 3, close);
  if (k >= len)
    return 0;
  m->st = i;
  m->en = k + 3;
  return 1;
}

static int find_insertion(const char *s, size_t len, size_t from, Match *m) {
  return find_delimited(s, len, from, "{++", "++}", m);
}
static int find_deletion(const char *s, size_t len, size_t from, Match *m) {
  return find_delimited(s, len, from, "{--", "--}", m);
}
static int find_substitution(const char *s, size_t len, size_t from, Match *m) {
  return find_delimited(s, len, from, "{~~", "~~}", m);
}
static int find_highlight(const char *s, size_t len, size_t from, Match *m) {
  return find_delimited(s, len, from, "{==", "==}", m);
}
static int find_comment(const char *s, size_t len, size_t from, Match *m) {
  return find_delimited(s, len, from, "{>>", "<<}", m);
}

/* `\{[@#][^}\n]*\}`: an attribution or change-item token. */
static int find_token(const char *s, size_t len, size_t from, Match *m) {
  for (size_t i = from; i + 1 < len; i++) {
    if (s[i] != '{' || (s[i + 1] != '@' && s[i + 1] != '#'))
      continue;
    size_t k = i + 2;
    while (k < len && s[k] != '}' && s[k] != '\n')
      k++;
    if (k < len && s[k] == '}') {
      m->st = i;
      m->en = k + 1;
      return 1;
    }
  }
  return 0;
}

static const Finder REVIEW_MARKS[] = {find_insertion,    find_deletion,
                                      find_substitution, find_highlight,
                                      find_comment,      find_token};

static int not_paren_line(char c) { return c != '(' && c != ')' && c != '\n'; }

/* `\((?:->|<-|<~) [^()\n]*(?:\([^()\n]*\)[^()\n]*)*\)`: a citation shape. */
static int find_citation(const char *s, size_t len, size_t from, Match *m) {
  for (size_t i = from; i + 3 < len; i++) {
    if (s[i] != '(' || s[i + 3] != ' ')
      continue;
    if (strncmp(s + i + 1, "->", 2) != 0 && strncmp(s + i + 1, "<-", 2) != 0 &&
        strncmp(s + i + 1, "<~", 2) != 0)
      continue;
    size_t k = i + 4;
    for (;;) {
      while (k < len && not_paren_line(s[k]))
        k++;
      if (k >= len || s[k] == '\n')
        break;
      if (s[k] == ')') {
        m->st = i;
        m->en = k + 1;
        return 1;
      }
      k++; /* '(' */
      while (k < len && not_paren_line(s[k]))
        k++;
      if (k >= len || s[k] != ')')
        break;
      k++;
    }
  }
  return 0;
}

/* `<open>[^<stop>\n]*<stop>` for two-byte `open`: span attributes
 * (`]{`…`}`) and link destinations (`](`…`)`). */
static int find_bracketed(const char *s, size_t len, size_t from,
                          const char *open, char stop, Match *m) {
  for (size_t i = find_sub(s, len, from, open); i < len;
       i = find_sub(s, len, i + 1, open)) {
    size_t k = i + 2;
    while (k < len && s[k] != stop && s[k] != '\n')
      k++;
    if (k < len && s[k] == stop) {
      m->st = i;
      m->en = k + 1;
      return 1;
    }
  }
  return 0;
}

static int find_span_attributes(const char *s, size_t len, size_t from,
                                Match *m) {
  return find_bracketed(s, len, from, "]{", '}', m);
}

static int find_link_destination(const char *s, size_t len, size_t from,
                                 Match *m) {
  return find_bracketed(s, len, from, "](", ')', m);
}

/* `\[([^\[\]\n]+)\]\(#([^()\s]+)\)`: a link to a heading of this document. */
static int find_same_document_link(const char *s, size_t len, size_t from,
                                   Match *m) {
  for (size_t i = from; i < len; i++) {
    if (s[i] != '[')
      continue;
    size_t k = i + 1;
    while (k < len && s[k] != '[' && s[k] != ']' && s[k] != '\n')
      k++;
    if (k == i + 1 || k + 2 >= len || s[k] != ']' || s[k + 1] != '(' ||
        s[k + 2] != '#')
      continue;
    size_t q = k + 3;
    while (q < len) {
      size_t n;
      unsigned long c = cp_at(s, len, q, &n);
      if (c == '(' || c == ')' || js_ws(c))
        break;
      q += n;
    }
    if (q == k + 3 || q >= len || s[q] != ')')
      continue;
    m->st = i;
    m->en = q + 1;
    m->g1s = i + 1;
    m->g1e = k;
    m->g2s = k + 3;
    m->g2e = q;
    return 1;
  }
  return 0;
}

static void emit_same_document_link(SomBuf *out, const char *s, const Match *m,
                                    void *ctx) {
  (void)ctx;
  size_t id_len = m->g1e - m->g1s;
  size_t last = m->g2s;
  for (size_t i = m->g2s; i < m->g2e; i++) {
    if (s[i] == '/')
      last = i + 1;
  }
  if (m->g2e - last == id_len && strncmp(s + last, s + m->g1s, id_len) == 0) {
    som_buf_putc(out, '[');
    som_buf_putn(out, s + m->g1s, id_len);
    som_buf_putc(out, ']');
  } else {
    som_buf_putn(out, s + m->st, m->en - m->st);
  }
}

static int is_alpha(char c) {
  return (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z');
}
static int is_digit(char c) { return c >= '0' && c <= '9'; }

/* The end of a run of code points that are no white space and none of
 * `stops` (ASCII), from `i`. */
static size_t run_not(const char *s, size_t len, size_t i, const char *stops) {
  while (i < len) {
    size_t n;
    unsigned long c = cp_at(s, len, i, &n);
    if (js_ws(c) || (c < 0x80 && strchr(stops, (int)c) != NULL))
      break;
    i += n;
  }
  return i;
}

/* `<(?:[A-Za-z][A-Za-z0-9+.\-]{1,31}:[^\s<>]*|[^\s<>@]+@[^\s<>@]+)>`. */
static int find_autolink(const char *s, size_t len, size_t from, Match *m) {
  for (size_t i = from; i < len; i++) {
    if (s[i] != '<')
      continue;
    size_t j = i + 1;
    if (j < len && is_alpha(s[j])) {
      size_t r = j + 1;
      while (r < len && (is_alpha(s[r]) || is_digit(s[r]) || s[r] == '+' ||
                         s[r] == '.' || s[r] == '-'))
        r++;
      size_t run = r - (j + 1);
      if (run >= 1 && run <= 31 && r < len && s[r] == ':') {
        size_t q = run_not(s, len, r + 1, "<>");
        if (q < len && s[q] == '>') {
          m->st = i;
          m->en = q + 1;
          return 1;
        }
      }
    }
    size_t a = run_not(s, len, j, "<>@");
    if (a > j && a < len && s[a] == '@') {
      size_t b = run_not(s, len, a + 1, "<>@");
      if (b > a + 1 && b < len && s[b] == '>') {
        m->st = i;
        m->en = b + 1;
        return 1;
      }
    }
  }
  return 0;
}

/* Whether `s[i]` starts `name`, any case (ASCII). */
static int ci_prefix(const char *s, size_t len, size_t i, const char *name) {
  size_t n = strlen(name);
  if (i + n > len)
    return 0;
  for (size_t k = 0; k < n; k++) {
    char c = s[i + k];
    if (c >= 'A' && c <= 'Z')
      c = (char)(c - 'A' + 'a');
    if (c != name[k])
      return 0;
  }
  return 1;
}

/* `<!--[\s\S]*?-->|</?(?:a|br|details|summary)(?:\s[^<>]*)?/?>`, any case. */
static int find_allowed_html(const char *s, size_t len, size_t from, Match *m) {
  static const char *const names[] = {"a", "br", "details", "summary"};
  for (size_t i = from; i < len; i++) {
    if (s[i] != '<')
      continue;
    if (strncmp(s + i, "<!--", 4) == 0) {
      size_t k = find_sub(s, len, i + 4, "-->");
      if (k < len) {
        m->st = i;
        m->en = k + 3;
        return 1;
      }
    }
    size_t j = i + 1;
    if (j < len && s[j] == '/')
      j++;
    for (size_t a = 0; a < 4; a++) {
      if (!ci_prefix(s, len, j, names[a]))
        continue;
      size_t q = j + strlen(names[a]);
      size_t n = 0;
      unsigned long c = q < len ? cp_at(s, len, q, &n) : 0;
      if (q < len && js_ws(c)) {
        size_t k = q + n;
        while (k < len && s[k] != '<' && s[k] != '>')
          k++;
        if (k < len && s[k] == '>') {
          m->st = i;
          m->en = k + 1;
          return 1;
        }
        continue;
      }
      if (q < len && s[q] == '/' && q + 1 < len && s[q + 1] == '>') {
        m->st = i;
        m->en = q + 2;
        return 1;
      }
      if (q < len && s[q] == '>') {
        m->st = i;
        m->en = q + 1;
        return 1;
      }
    }
  }
  return 0;
}

static int is_name_char(char c) {
  return is_alpha(c) || is_digit(c) || c == '_' || c == '.' || c == '-';
}

/* `(?<![\]\p{L}\p{N}])<([A-Za-z][A-Za-z0-9_.\-]*(?: [A-Za-z0-9_.\-]+)*)>`. */
static int find_placeholder_tag(const char *s, size_t len, size_t from,
                                Match *m) {
  for (size_t i = from; i + 1 < len; i++) {
    if (s[i] != '<' || !is_alpha(s[i + 1]))
      continue;
    if (i > 0) {
      unsigned long p = cp_before(s, len, i);
      if (p == ']' || is_ln(p))
        continue;
    }
    size_t k = i + 2;
    while (k < len && is_name_char(s[k]))
      k++;
    while (k + 1 < len && s[k] == ' ' && is_name_char(s[k + 1])) {
      k++;
      while (k < len && is_name_char(s[k]))
        k++;
    }
    if (k < len && s[k] == '>') {
      m->st = i;
      m->en = k + 1;
      m->g1s = i + 1;
      m->g1e = k;
      return 1;
    }
  }
  return 0;
}

static void emit_placeholder_tag(SomBuf *out, const char *s, const Match *m,
                                 void *ctx) {
  (void)ctx;
  som_buf_putc(out, '{');
  som_buf_putn(out, s + m->g1s, m->g1e - m->g1s);
  som_buf_putc(out, '}');
}

/* `(?<![\w/:.@\-])(?:https?|ftp)://[^\s<>]+`. */
static int find_bare_url(const char *s, size_t len, size_t from, Match *m) {
  for (size_t i = from; i < len; i++) {
    size_t k;
    if (strncmp(s + i, "https://", 8) == 0)
      k = i + 8;
    else if (strncmp(s + i, "http://", 7) == 0)
      k = i + 7;
    else if (strncmp(s + i, "ftp://", 6) == 0)
      k = i + 6;
    else
      continue;
    if (i > 0) {
      char p = s[i - 1];
      if (is_alpha(p) || is_digit(p) || p == '_' || p == '/' || p == ':' ||
          p == '.' || p == '@' || p == '-')
        continue;
    }
    size_t e = k;
    while (e < len) {
      size_t n;
      unsigned long c = cp_at(s, len, e, &n);
      if (js_ws(c) || c == '<' || c == '>' || c == 0xE000 || c == 0xE001)
        break;
      e += n;
    }
    if (e == k)
      continue;
    m->st = i;
    m->en = e;
    return 1;
  }
  return 0;
}

/* A bare URL without the punctuation that ends its sentence (GFM's
 * autolink rule): trailing `.,:;!?'"*_` and a `)` the URL does not open. The
 * URL's length. */
static size_t trim_url(const char *url, size_t len) {
  size_t end = len;
  while (end > 0) {
    char c = url[end - 1];
    if (strchr(".,:;!?'\"*_", c) != NULL) {
      end--;
      continue;
    }
    if (c == ')') {
      size_t open = 0, close = 0;
      for (size_t i = 0; i < end; i++) {
        if (url[i] == '(')
          open++;
        else if (url[i] == ')')
          close++;
      }
      if (close > open) {
        end--;
        continue;
      }
    }
    break;
  }
  return end;
}

/* Whether `url` (`len` bytes) holds a mark of a schematic URL: an ellipsis
 * `…` or a `{placeholder}` brace (`[…{}]`). */
static int is_schematic_url(const char *url, size_t len) {
  for (size_t i = 0; i < len; i++) {
    if (url[i] == '{' || url[i] == '}')
      return 1;
    if (i + 2 < len && (unsigned char)url[i] == 0xE2 &&
        (unsigned char)url[i + 1] == 0x80 && (unsigned char)url[i + 2] == 0xA6)
      return 1;
  }
  return 0;
}

static void emit_bare_url(SomBuf *out, const char *s, const Match *m,
                          void *ctx) {
  size_t len = m->en - m->st;
  size_t url = trim_url(s + m->st, len);
  /* A schematic URL (`https://…/t/{slug}`) names no address: an autolink
   * would link to nothing, so it is left for the author (a code span). */
  if (is_schematic_url(s + m->st, url)) {
    som_buf_putn(out, s + m->st, len);
    return;
  }
  SomBuf b;
  som_buf_init(&b);
  som_buf_putc(&b, '<');
  som_buf_putn(&b, s + m->st, url);
  som_buf_putc(&b, '>');
  char *link = som_buf_take(&b);
  mask_put((Masks *)ctx, out, link, strlen(link));
  free(link);
  som_buf_putn(out, s + m->st + url, len - url);
}

/* Whether no letter, number or `_` stands at `s[i]` (`(?![\p{L}\p{N}_])`). */
static int no_word_at(const char *s, size_t len, size_t i) {
  if (i >= len)
    return 1;
  size_t n;
  unsigned long c = cp_at(s, len, i, &n);
  return c != '_' && !is_ln(c);
}

/* `(?<![\p{L}\p{N}_])_{n}(?![\s_])([^\n]*?[^\s_])_{n}(?![\p{L}\p{N}_])` for
 * `n` underscores: `__strong__` (2) and `_emphasis_` (1). */
static int find_underscored(const char *s, size_t len, size_t from, size_t n,
                            Match *m) {
  for (size_t i = from; i + n < len; i++) {
    if (s[i] != '_' || (n == 2 && s[i + 1] != '_'))
      continue;
    if (i > 0) {
      unsigned long p = cp_before(s, len, i);
      if (p == '_' || is_ln(p))
        continue;
    }
    size_t c0 = i + n;
    size_t w;
    unsigned long first = cp_at(s, len, c0, &w);
    if (js_ws(first) || first == '_')
      continue;
    size_t k = c0;
    while (k < len) {
      unsigned long c = cp_at(s, len, k, &w);
      if (c == '\n')
        break;
      k += w;
      /* The content [c0, k) ends with `c`. */
      if (js_ws(c) || c == '_')
        continue;
      if (k + n <= len && s[k] == '_' && (n == 1 || s[k + 1] == '_') &&
          no_word_at(s, len, k + n)) {
        m->st = i;
        m->en = k + n;
        m->g1s = c0;
        m->g1e = k;
        return 1;
      }
    }
  }
  return 0;
}

static int find_strong(const char *s, size_t len, size_t from, Match *m) {
  return find_underscored(s, len, from, 2, m);
}

static int find_emphasis(const char *s, size_t len, size_t from, Match *m) {
  return find_underscored(s, len, from, 1, m);
}

/* `**x**` / `*x*` for the group, or the match as written when the group
 * holds a `*`. `ctx` is the delimiter. */
static void emit_starred(SomBuf *out, const char *s, const Match *m,
                         void *ctx) {
  const char *d = (const char *)ctx;
  size_t g = m->g1e - m->g1s;
  if (memchr(s + m->g1s, '*', g) != NULL) {
    som_buf_putn(out, s + m->st, m->en - m->st);
    return;
  }
  som_buf_puts(out, d);
  som_buf_putn(out, s + m->g1s, g);
  som_buf_puts(out, d);
}

/* Masks every code span (CommonMark: a backtick run closed by the next run
 * of the same length); an unclosed run and an escaped backtick stay text. */
static char *mask_code_spans(const char *s, Masks *m) {
  size_t len = strlen(s);
  SomBuf b;
  som_buf_init(&b);
  size_t i = 0;
  while (i < len) {
    /* A backslash escape outside a code span: an escaped backtick opens
     * none. */
    if (s[i] == '\\' && i + 1 < len) {
      som_buf_putn(&b, s + i, 2);
      i += 2;
      continue;
    }
    if (s[i] != '`') {
      som_buf_putc(&b, s[i++]);
      continue;
    }
    size_t n = i;
    while (n < len && s[n] == '`')
      n++;
    size_t run = n - i;
    size_t k = n;
    long long close = -1;
    while (k < len) {
      if (s[k] != '`') {
        k++;
        continue;
      }
      size_t e = k;
      while (e < len && s[e] == '`')
        e++;
      if (e - k == run) {
        close = (long long)e;
        break;
      }
      k = e;
    }
    if (close < 0) {
      som_buf_putn(&b, s + i, n - i);
      i = n;
    } else {
      mask_put(m, &b, s + i, (size_t)close - i);
      i = (size_t)close;
    }
  }
  return som_buf_take(&b);
}

/* `text` with what the normalizer never touches inline masked in `m`: code
 * spans, escapes, review marks and tokens, citation shapes, span
 * attributes. Owned. */
static char *mask_literals_head(const char *text, Masks *m) {
  char *s = mask_code_spans(text, m);
  s = mask_all(m, s, find_escape);
  for (size_t i = 0; i < sizeof(REVIEW_MARKS) / sizeof(REVIEW_MARKS[0]); i++)
    s = mask_all(m, s, REVIEW_MARKS[i]);
  s = mask_all(m, s, find_citation);
  s = mask_all(m, s, find_span_attributes);
  return s;
}

/* The inline rules over one run of prose lines. Owned. */
static char *normalize_inline_text(const char *text) {
  Masks m;
  som_strlist_init(&m.parts);
  char *s = mask_literals_head(text, &m);
  /* A reference to a section of this document is its id in brackets. */
  s = replace_all(s, find_same_document_link, emit_same_document_link, NULL);
  s = mask_all(&m, s, find_link_destination);
  s = mask_all(&m, s, find_autolink);
  s = mask_all(&m, s, find_allowed_html);
  s = replace_all(s, find_placeholder_tag, emit_placeholder_tag, NULL);
  s = replace_all(s, find_bare_url, emit_bare_url, &m);
  s = replace_all(s, find_strong, emit_starred, (void *)"**");
  s = replace_all(s, find_emphasis, emit_starred, (void *)"*");
  s = mask_restore(&m, s);
  som_strlist_free(&m.parts);
  return s;
}

/* ---- lines ---------------------------------------------------------------
 */

/* What a line of a value is, for the normalizer. */
enum {
  LINE_PROSE = 0, /* text the normalizer writes canonically */
  LINE_CODE = 1,  /* a fence line or a line inside fenced code */
  LINE_QUOTE = 2, /* a blockquote line */
  LINE_DIV = 3,   /* a reading-notation div fence, or a codec div's line */
};

/* The leading spaces of `s`, when at most three; -1 otherwise. */
static long lead3(const char *s) {
  long n = 0;
  while (s[n] == ' ')
    n++;
  return n <= 3 ? n : -1;
}

/* Whether `s` from `i` is JavaScript white space to its end. */
static int ws_to_end(const char *s, size_t len, size_t i) {
  while (i < len) {
    size_t n;
    if (!js_ws(cp_at(s, len, i, &n)))
      return 0;
    i += n;
  }
  return 1;
}

/* `s` from `i` past JavaScript white space. */
static size_t skip_ws(const char *s, size_t len, size_t i) {
  while (i < len) {
    size_t n;
    if (!js_ws(cp_at(s, len, i, &n)))
      break;
    i += n;
  }
  return i;
}

/* `^ {0,3}:{3,}`: the end of the colons, 0 when none. */
static size_t div_fence(const char *s) {
  long n = lead3(s);
  if (n < 0)
    return 0;
  size_t k = (size_t)n;
  while (s[k] == ':')
    k++;
  return k - (size_t)n >= 3 ? k : 0;
}

/* `^ {0,3}:{3,}\s*$`. */
static int div_close(const char *s) {
  size_t k = div_fence(s);
  return k > 0 && ws_to_end(s, strlen(s), k);
}

/* `^ {0,3}:{3,}\s*(?:\{\.(?:refs|records|rejected)(?:[\s}])[^}]*\}?|
 * (?:refs|records|rejected))\s*$`: a div the codec writes. */
static int codec_div_open(const char *s) {
  static const char *const names[] = {"refs", "records", "rejected"};
  size_t len = strlen(s);
  size_t k = div_fence(s);
  if (k == 0)
    return 0;
  k = skip_ws(s, len, k);
  if (strncmp(s + k, "{.", 2) == 0) {
    for (size_t a = 0; a < 3; a++) {
      if (!starts_with(s + k + 2, names[a]))
        continue;
      size_t q = k + 2 + strlen(names[a]);
      if (q >= len)
        return 0;
      size_t n;
      unsigned long c = cp_at(s, len, q, &n);
      if (c != '}' && !js_ws(c))
        return 0;
      size_t r = q + n;
      const char *brace = strchr(s + r, '}');
      return brace == NULL || ws_to_end(s, len, (size_t)(brace - s) + 1);
    }
    return 0;
  }
  for (size_t a = 0; a < 3; a++) {
    if (starts_with(s + k, names[a]))
      return ws_to_end(s, len, k + strlen(names[a]));
  }
  return 0;
}

/* `^ {0,3}>`. */
static int quote_line(const char *s) {
  long n = lead3(s);
  return n >= 0 && s[n] == '>';
}

/* `^ {0,3}(`{3,}|~{3,})(.*)$`: the fence's character and length, and
 * whether the rest holds a backtick. */
static int fence_open(const char *s, char *ch, size_t *run, int *tick) {
  long n = lead3(s);
  if (n < 0 || (s[n] != '`' && s[n] != '~'))
    return 0;
  size_t len = strlen(s);
  char c = s[n];
  size_t k = (size_t)n;
  while (s[k] == c)
    k++;
  if (k - (size_t)n < 3)
    return 0;
  /* `.` stops at a line terminator: the rest holds none. */
  for (size_t i = k; i < len;) {
    size_t w;
    unsigned long u = cp_at(s, len, i, &w);
    if (u == '\r' || u == 0x2028 || u == 0x2029)
      return 0;
    i += w;
  }
  *ch = c;
  *run = k - (size_t)n;
  *tick = strchr(s + k, '`') != NULL;
  return 1;
}

/* `^ {0,3}(`{3,}|~{3,})\s*$`. */
static int fence_close(const char *s, char *ch, size_t *run) {
  long n = lead3(s);
  if (n < 0 || (s[n] != '`' && s[n] != '~'))
    return 0;
  char c = s[n];
  size_t k = (size_t)n;
  while (s[k] == c)
    k++;
  if (k - (size_t)n < 3 || !ws_to_end(s, strlen(s), k))
    return 0;
  *ch = c;
  *run = k - (size_t)n;
  return 1;
}

/* The kind of every line (owned array, one per line). */
static int *classify(const SomStrList *lines) {
  int *kinds = calloc(lines->len ? lines->len : 1, sizeof(int));
  char fence = 0;
  size_t fence_len = 0;
  /* Inside a div the codec writes (its fences included): the depth of the
   * divs open in it. */
  size_t codec_div = 0;
  for (size_t i = 0; i < lines->len; i++) {
    const char *line = lines->items[i];
    if (codec_div > 0) {
      kinds[i] = LINE_DIV;
      if (div_close(line))
        codec_div--;
      else if (div_fence(line) > 0)
        codec_div++;
      continue;
    }
    if (fence == 0 && codec_div_open(line)) {
      kinds[i] = LINE_DIV;
      codec_div = 1;
      continue;
    }
    if (fence != 0) {
      kinds[i] = LINE_CODE;
      char c;
      size_t run;
      if (fence_close(line, &c, &run) && c == fence && run >= fence_len)
        fence = 0;
      continue;
    }
    char c;
    size_t run;
    int tick;
    if (fence_open(line, &c, &run, &tick) && !(c == '`' && tick)) {
      fence = c;
      fence_len = run;
      kinds[i] = LINE_CODE;
    } else if (quote_line(line)) {
      kinds[i] = LINE_QUOTE;
    } else if (div_fence(line) > 0) {
      kinds[i] = LINE_DIV;
    } else {
      kinds[i] = LINE_PROSE;
    }
  }
  return kinds;
}

/* The prose runs of `lines` (kinds `kinds`) through `f`, every other line as
 * written, into `out` (initialised by the callee). */
static void each_prose_run(const SomStrList *lines, const int *kinds,
                           char *(*f)(const char *text, void *ctx), void *ctx,
                           SomStrList *out) {
  som_strlist_init(out);
  size_t i = 0;
  while (i < lines->len) {
    if (kinds[i] != LINE_PROSE) {
      som_strlist_push_copy(out, lines->items[i++]);
      continue;
    }
    size_t j = i;
    while (j < lines->len && kinds[j] == LINE_PROSE)
      j++;
    SomStrList run;
    som_strlist_init(&run);
    for (size_t k = i; k < j; k++)
      som_strlist_push_copy(&run, lines->items[k]);
    char *text = som_strlist_join(&run, "\n");
    som_strlist_free(&run);
    char *done = f(text, ctx);
    free(text);
    SomStrList parts;
    split_lines(done, &parts);
    free(done);
    for (size_t k = 0; k < parts.len; k++)
      som_strlist_push_copy(out, parts.items[k]);
    som_strlist_free(&parts);
    i = j;
  }
}

/* ---- blocks ----------------------------------------------------------------
 */

typedef struct {
  char *text; /* owned */
  int kind;
} Line;

typedef struct {
  Line *items;
  size_t len, cap;
} Lines;

static void lines_push(Lines *v, char *owned, int kind) {
  if (v->len == v->cap) {
    v->cap = v->cap ? v->cap * 2 : 16;
    v->items = realloc(v->items, v->cap * sizeof(Line));
  }
  v->items[v->len].text = owned;
  v->items[v->len].kind = kind;
  v->len++;
}

static void lines_free(Lines *v) {
  for (size_t i = 0; i < v->len; i++)
    free(v->items[i].text);
  free(v->items);
  v->items = NULL;
  v->len = v->cap = 0;
}

static int is_blank_line(const Line *l) {
  return l->kind == LINE_PROSE && blank(l->text);
}

/* `(?<!\\)\|`: an unescaped pipe. */
static int has_pipe(const char *s) {
  for (size_t i = 0; s[i] != '\0'; i++) {
    if (s[i] == '|' && (i == 0 || s[i - 1] != '\\'))
      return 1;
  }
  return 0;
}

/* `^ {0,3}\|?\s*:?-+:?\s*(?:\|\s*:?-+:?\s*)*\|?\s*$`: a delimiter row. */
static int delimiter_row(const char *s) {
  size_t len = strlen(s);
  size_t n = 0;
  while (s[n] == ' ')
    n++;
  size_t p = (n <= 3 && s[n] == '|') ? n + 1 : 0;
  p = skip_ws(s, len, p);
  for (;;) {
    /* A cell: `:?-+:?\s*`. */
    if (s[p] == ':')
      p++;
    size_t dashes = p;
    while (s[p] == '-')
      p++;
    if (p == dashes)
      return 0;
    if (s[p] == ':')
      p++;
    p = skip_ws(s, len, p);
    if (s[p] != '|')
      return p == len;
    size_t q = skip_ws(s, len, p + 1);
    if (s[q] == ':' || s[q] == '-') {
      p = q;
      continue;
    }
    return q == len;
  }
}

/* Splits a table row on its unescaped pipes, the outer ones dropped, into
 * `out` (initialised by the callee). */
static void cells_of(const char *row, SomStrList *out) {
  som_strlist_init(out);
  char *r0 = trim_dup(row);
  char *r = r0;
  size_t len = strlen(r);
  if (len > 0 && r[0] == '|') {
    r++;
    len--;
  }
  if (len > 0 && r[len - 1] == '|' && !(len >= 2 && r[len - 2] == '\\'))
    len--;
  SomBuf b;
  som_buf_init(&b);
  for (size_t i = 0; i < len; i++) {
    if (r[i] == '\\' && i + 1 < len) {
      som_buf_putc(&b, r[i]);
      som_buf_putc(&b, r[i + 1]);
      i++;
    } else if (r[i] == '|') {
      char *c = som_buf_take(&b);
      som_strlist_push(out, trim_dup(c));
      free(c);
    } else {
      som_buf_putc(&b, r[i]);
    }
  }
  char *c = som_buf_take(&b);
  som_strlist_push(out, trim_dup(c));
  free(c);
  free(r0);
}

static char *delimiter_cell(const char *c) {
  size_t n = strlen(c);
  SomBuf b;
  som_buf_init(&b);
  if (n > 0 && c[0] == ':')
    som_buf_putc(&b, ':');
  som_buf_puts(&b, "---");
  if (n > 0 && c[n - 1] == ':')
    som_buf_putc(&b, ':');
  return som_buf_take(&b);
}

static size_t cell_count(const char *row) {
  SomStrList c;
  cells_of(row, &c);
  size_t n = c.len;
  som_strlist_free(&c);
  return n;
}

static char *table_row(const char *row) {
  SomStrList c;
  cells_of(row, &c);
  char *out = spec_markdown_table_row_list(&c);
  som_strlist_free(&c);
  return out;
}

static void tables(Lines *in, Lines *out) {
  memset(out, 0, sizeof(*out));
  size_t i = 0;
  while (i < in->len) {
    const Line *l = &in->items[i];
    int is_table = l->kind == LINE_PROSE && has_pipe(l->text) &&
                   i + 1 < in->len && in->items[i + 1].kind == LINE_PROSE &&
                   has_pipe(in->items[i + 1].text) &&
                   delimiter_row(in->items[i + 1].text) &&
                   cell_count(l->text) == cell_count(in->items[i + 1].text);
    if (!is_table) {
      lines_push(out, som_strdup(l->text), l->kind);
      i++;
      continue;
    }
    if (out->len > 0 && !is_blank_line(&out->items[out->len - 1]))
      lines_push(out, som_strdup(""), LINE_PROSE);
    lines_push(out, table_row(l->text), LINE_PROSE);
    SomStrList dc;
    cells_of(in->items[i + 1].text, &dc);
    SomStrList delims;
    som_strlist_init(&delims);
    for (size_t k = 0; k < dc.len; k++)
      som_strlist_push(&delims, delimiter_cell(dc.items[k]));
    lines_push(out, spec_markdown_table_row_list(&delims), LINE_PROSE);
    som_strlist_free(&dc);
    som_strlist_free(&delims);
    size_t j = i + 2;
    while (j < in->len && in->items[j].kind == LINE_PROSE &&
           !blank(in->items[j].text) && has_pipe(in->items[j].text)) {
      lines_push(out, table_row(in->items[j].text), LINE_PROSE);
      j++;
    }
    if (j < in->len && !is_blank_line(&in->items[j]))
      lines_push(out, som_strdup(""), LINE_PROSE);
    i = j;
  }
}

/* `^( *)([-*+]|\d{1,9}[.)])( +|$)`: a list item. */
static int list_item(const char *s) {
  size_t k = 0;
  while (s[k] == ' ')
    k++;
  if (s[k] == '-' || s[k] == '*' || s[k] == '+') {
    k++;
  } else {
    size_t d = k;
    while (is_digit(s[k]))
      k++;
    if (k == d || k - d > 9 || (s[k] != '.' && s[k] != ')'))
      return 0;
    k++;
  }
  return s[k] == ' ' || s[k] == '\0';
}

/* `^( *)[-*+] +\S`: a bullet item; its indent in `*indent`. */
static int bullet_item(const char *s, size_t *indent) {
  size_t len = strlen(s);
  size_t k = 0;
  while (s[k] == ' ')
    k++;
  if (s[k] != '-' && s[k] != '*' && s[k] != '+')
    return 0;
  size_t sp = k + 1;
  size_t q = sp;
  while (s[q] == ' ')
    q++;
  if (q == sp || q >= len)
    return 0;
  size_t n;
  if (js_ws(cp_at(s, len, q, &n)))
    return 0;
  *indent = k;
  return 1;
}

/* `^\*\*(?![\s*])([^*\n]*[^\s*])\*\*$`: a bold line; its label (owned) in
 * `*label`. */
static int bold_line(const char *s, char **label) {
  size_t len = strlen(s);
  if (len < 5 || strncmp(s, "**", 2) != 0 || strcmp(s + len - 2, "**") != 0)
    return 0;
  size_t b = 2, e = len - 2;
  for (size_t i = b; i < e; i++) {
    if (s[i] == '*' || s[i] == '\n')
      return 0;
  }
  size_t n;
  if (js_ws(cp_at(s, len, b, &n)) || js_ws(cp_before(s, len, e)))
    return 0;
  *label = som_strdup_n(s + b, e - b);
  return 1;
}

/* Whether `l` can follow a bold line as the paragraph it heads. */
static int is_paragraph_line(const Line *l) {
  const char *t = l->text;
  return l->kind == LINE_PROSE && !blank(t) && t[0] != ' ' &&
         !starts_with(t, "**") && t[0] != '|' && !starts_with(t, "\\#") &&
         t[0] != '<' && !list_item(t);
}

static void lead_ins(Lines *in, Lines *out) {
  memset(out, 0, sizeof(*out));
  size_t i = 0;
  while (i < in->len) {
    const Line *l = &in->items[i];
    char *label = NULL;
    int bold = l->kind == LINE_PROSE && bold_line(l->text, &label);
    int starts_block =
        out->len == 0 || is_blank_line(&out->items[out->len - 1]);
    if (bold && starts_block) {
      size_t j = i + 1;
      if (j < in->len && is_blank_line(&in->items[j]))
        j++;
      if (j < in->len && is_paragraph_line(&in->items[j])) {
        size_t n = strlen(label);
        int stop = strchr(".:!?", label[n - 1]) == NULL;
        SomBuf b;
        som_buf_init(&b);
        som_buf_puts(&b, "**");
        som_buf_puts(&b, label);
        if (stop)
          som_buf_putc(&b, '.');
        som_buf_puts(&b, "** ");
        som_buf_puts(&b, in->items[j].text);
        lines_push(out, som_buf_take(&b), LINE_PROSE);
        free(label);
        i = j + 1;
        continue;
      }
    }
    free(label);
    lines_push(out, som_strdup(l->text), l->kind);
    i++;
  }
}

/* Bullet lists nested by three or four spaces are written with two-space
 * nesting, where that keeps the structure: every line of the list a bullet
 * item, every indent a multiple of the unit, no level skipped. In place. */
static void lists(Lines *ls) {
  size_t i = 0;
  while (i < ls->len) {
    size_t ind;
    if (ls->items[i].kind != LINE_PROSE ||
        !bullet_item(ls->items[i].text, &ind)) {
      i++;
      continue;
    }
    size_t j = i;
    while (j < ls->len && ls->items[j].kind == LINE_PROSE &&
           !blank(ls->items[j].text))
      j++;
    size_t count = j - i;
    size_t *indents = calloc(count, sizeof(size_t));
    int safe = 1;
    for (size_t k = 0; k < count; k++) {
      if (!bullet_item(ls->items[i + k].text, &indents[k])) {
        safe = 0;
        break;
      }
    }
    size_t unit = 0;
    if (safe) {
      for (size_t k = 0; k < count; k++) {
        if (indents[k] > 0 && (unit == 0 || indents[k] < unit))
          unit = indents[k];
      }
    }
    /* Four spaces under a two-column bullet still nest; more would read as
     * indented code, so only a unit of three or four is rewritten. */
    if (safe && unit > 2 && unit <= 4 && indents[0] == 0) {
      size_t level = 0;
      for (size_t k = 0; k < count; k++) {
        if (indents[k] % unit != 0 || indents[k] / unit > level + 1)
          safe = 0;
        level = indents[k] / unit;
      }
      if (safe) {
        for (size_t k = 0; k < count; k++) {
          SomBuf b;
          som_buf_init(&b);
          for (size_t lv = 0; lv < indents[k] / unit; lv++)
            som_buf_puts(&b, "  ");
          som_buf_puts(&b, ls->items[i + k].text + indents[k]);
          free(ls->items[i + k].text);
          ls->items[i + k].text = som_buf_take(&b);
        }
      }
    }
    free(indents);
    i = j;
  }
}

/* Single blank lines, none at the start or the end; a prose line of white
 * space alone is blank. */
static void blank_lines(Lines *ls, SomStrList *out) {
  som_strlist_init(out);
  int pending = 0;
  for (size_t i = 0; i < ls->len; i++) {
    if (is_blank_line(&ls->items[i])) {
      pending = out->len > 0;
      continue;
    }
    if (pending)
      som_strlist_push_copy(out, "");
    pending = 0;
    som_strlist_push_copy(out, ls->items[i].text);
  }
}

static char *inline_run(const char *text, void *ctx) {
  (void)ctx;
  return normalize_inline_text(text);
}

char *spec_normalize_value_markdown(const char *text) {
  SomStrList lines;
  split_lines(text, &lines);
  int *kinds = classify(&lines);
  SomStrList inl;
  each_prose_run(&lines, kinds, inline_run, NULL, &inl);
  Lines ls;
  memset(&ls, 0, sizeof(ls));
  for (size_t i = 0; i < inl.len; i++)
    lines_push(&ls, som_strdup(inl.items[i]),
               i < lines.len ? kinds[i] : LINE_PROSE);
  Lines t, l;
  tables(&ls, &t);
  lead_ins(&t, &l);
  lists(&l);
  SomStrList out;
  blank_lines(&l, &out);
  char *joined = som_strlist_join(&out, "\n");
  som_strlist_free(&out);
  lines_free(&ls);
  lines_free(&t);
  lines_free(&l);
  som_strlist_free(&inl);
  som_strlist_free(&lines);
  free(kinds);
  return joined;
}

/* ---- where it applies ----------------------------------------------------
 */

/* Whether `field` holds embedded content (its content type `Embedded`). */
static int is_embedded(const SpecField *field) {
  if (field == NULL)
    return 0;
  const char *type = NULL;
  if (field->content_type != NULL && field->content_type[0] != '\0') {
    type = field->content_type;
  } else {
    const SpecAnnotation *a =
        spec_annotations_named(&field->annotations, "ContentType");
    if (a != NULL)
      type = som_json_as_str(spec_annotation_argument(a, "type"));
  }
  return type != NULL && strcmp(type, "Embedded") == 0;
}

int spec_value_is_markdown(const SpecReflection *r, const char *path,
                           const char *field) {
  if (field != NULL && strcmp(field, "@headline") == 0)
    return 0;
  SpecResolution res;
  if (!spec_reflection_resolve(r, path, &res))
    return 0;
  int ok = 0;
  if (field == NULL) {
    ok = strcmp(res.kind, SPEC_NODE_KIND_SCALAR) != 0 &&
         strcmp(res.kind, SPEC_NODE_KIND_ENUM_VALUE) != 0 &&
         strcmp(res.kind, SPEC_NODE_KIND_LIST_ITEM_SCALAR) != 0 &&
         !is_embedded(res.field);
  } else if (strcmp(res.kind, SPEC_NODE_KIND_FORM) == 0 && res.field != NULL) {
    for (size_t i = 0; i < res.field->form_fields_len; i++) {
      const FormFieldSpec *f = &res.field->form_fields[i];
      if (strcmp(f->name, field) != 0)
        continue;
      SomBuf t;
      som_buf_init(&t);
      for (const char *p = f->type != NULL ? f->type : ""; *p; p++) {
        if (*p != '?')
          som_buf_putc(&t, *p);
      }
      char *type = som_buf_take(&t);
      ok = !f->code && !f->url && f->enum_values.len == 0 &&
           f->refers_to.len == 0 && strcmp(type, "String") == 0;
      free(type);
      break;
    }
  }
  spec_resolution_free(&res);
  return ok;
}

int spec_value_is_url(const SpecReflection *r, const char *path,
                      const char *field) {
  if (field == NULL)
    return 0;
  SpecResolution res;
  if (!spec_reflection_resolve(r, path, &res))
    return 0;
  int ok = 0;
  if (strcmp(res.kind, SPEC_NODE_KIND_FORM) == 0 && res.field != NULL) {
    for (size_t i = 0; i < res.field->form_fields_len; i++) {
      const FormFieldSpec *f = &res.field->form_fields[i];
      if (strcmp(f->name, field) == 0) {
        ok = f->url != 0;
        break;
      }
    }
  }
  spec_resolution_free(&res);
  return ok;
}

/* The length of the scheme prefix `(?:https?|ftp)://` at `s`, 0 for none. */
static size_t url_scheme_len(const char *s, size_t len) {
  if (len >= 8 && strncmp(s, "https://", 8) == 0)
    return 8;
  if (len >= 7 && strncmp(s, "http://", 7) == 0)
    return 7;
  if (len >= 6 && strncmp(s, "ftp://", 6) == 0)
    return 6;
  return 0;
}

/* Whether `s[0, len)` is `(?:https?|ftp)://[^\s<>`...]+` as a whole, the
 * class also refusing `…`, `{` and `}` when `schematic` is set. */
static int is_one_url(const char *s, size_t len, int schematic) {
  size_t k = url_scheme_len(s, len);
  if (k == 0 || k == len)
    return 0;
  for (size_t i = k; i < len;) {
    size_t n;
    unsigned long c = cp_at(s, len, i, &n);
    if (js_ws(c) || c == '<' || c == '>' || c == '`')
      return 0;
    if (schematic && (c == 0x2026 || c == '{' || c == '}'))
      return 0;
    i += n;
  }
  return 1;
}

char *spec_url_autolink(const char *value) {
  const char *v = value != NULL ? value : "";
  size_t len = strlen(v);
  if (!is_one_url(v, len, 1))
    return som_strdup(v);
  SomBuf b;
  som_buf_init(&b);
  som_buf_putc(&b, '<');
  som_buf_putn(&b, v, len);
  som_buf_putc(&b, '>');
  return som_buf_take(&b);
}

char *spec_normalize_url_value(const char *value) {
  const char *v = value != NULL ? value : "";
  size_t b, e;
  trim_bounds(v, strlen(v), &b, &e);
  if (e - b >= 2 && v[b] == '<' && v[e - 1] == '>' &&
      is_one_url(v + b + 1, e - b - 2, 0))
    return som_strdup_n(v + b + 1, e - b - 2);
  return som_strdup(v);
}

char *spec_canonical_value(const SpecReflection *r, const char *path,
                           const char *field, const char *value) {
  if (spec_value_is_markdown(r, path, field))
    return spec_normalize_value_markdown(value != NULL ? value : "");
  if (field != NULL && spec_value_is_url(r, path, field))
    return spec_normalize_url_value(value);
  return som_strdup(value != NULL ? value : "");
}

void spec_canonical_values(const SpecModel *model, const SpecDocument *doc,
                           SpecDocument *out) {
  DocumentJson j;
  spec_document_to_json(doc, &j);
  spec_document_init(out);
  spec_document_load_json(out, &j);
  document_json_free(&j);
  SpecReflection refl = spec_reflection_make(model);
  SomStrList paths;
  spec_document_content_paths(out, &paths);
  for (size_t i = 0; i < paths.len; i++) {
    const char *path = paths.items[i];
    if (!spec_value_is_markdown(&refl, path, NULL))
      continue;
    const char *v = spec_document_content(out, path);
    char *c = spec_normalize_value_markdown(v != NULL ? v : "");
    if (strcmp(c, v != NULL ? v : "") != 0)
      spec_document_set_content(out, path, c);
    free(c);
  }
  som_strlist_free(&paths);
  spec_document_form_paths(out, &paths);
  for (size_t i = 0; i < paths.len; i++) {
    const char *path = paths.items[i];
    SomStrList fields;
    spec_document_form_field_names(out, path, &fields);
    for (size_t k = 0; k < fields.len; k++) {
      const char *field = fields.items[k];
      const char *v = spec_document_form_field(out, path, field);
      char *c = spec_canonical_value(&refl, path, field, v);
      if (strcmp(c, v != NULL ? v : "") != 0)
        spec_document_set_form_field(out, path, field, c);
      free(c);
    }
    som_strlist_free(&fields);
  }
  som_strlist_free(&paths);
}

/* ---- linking references in a rendition ----------------------------------
 */

/* `(?<![\]!\\])\[([A-Za-z0-9][A-Za-z0-9_.\-]*)\](?![(\[{:])`: a bare
 * reference. */
static int find_bare_reference(const char *s, size_t len, size_t from,
                               Match *m) {
  for (size_t i = from; i + 1 < len; i++) {
    if (s[i] != '[')
      continue;
    if (i > 0 && (s[i - 1] == ']' || s[i - 1] == '!' || s[i - 1] == '\\'))
      continue;
    char c = s[i + 1];
    if (!is_alpha(c) && !is_digit(c))
      continue;
    size_t k = i + 2;
    while (k < len && (is_name_char(s[k])))
      k++;
    if (k >= len || s[k] != ']')
      continue;
    char after = k + 1 < len ? s[k + 1] : '\0';
    if (after == '(' || after == '[' || after == '{' || after == ':')
      continue;
    m->st = i;
    m->en = k + 1;
    m->g1s = i + 1;
    m->g1e = k;
    return 1;
  }
  return 0;
}

typedef struct {
  SpecValueAnchorOf anchor_of;
  void *ctx;
} LinkCtx;

static void emit_bare_reference(SomBuf *out, const char *s, const Match *m,
                                void *ctx) {
  LinkCtx *lc = (LinkCtx *)ctx;
  char *id = som_strdup_n(s + m->g1s, m->g1e - m->g1s);
  char *anchor = lc->anchor_of(id, lc->ctx);
  if (anchor == NULL) {
    som_buf_putn(out, s + m->st, m->en - m->st);
  } else {
    som_buf_putc(out, '[');
    som_buf_puts(out, id);
    som_buf_puts(out, "](#");
    som_buf_puts(out, anchor);
    som_buf_putc(out, ')');
  }
  free(anchor);
  free(id);
}

static char *link_run(const char *text, void *ctx) {
  if (strchr(text, '[') == NULL)
    return som_strdup(text);
  Masks m;
  som_strlist_init(&m.parts);
  char *s = mask_literals_head(text, &m);
  s = mask_all(&m, s, find_link_destination);
  s = mask_all(&m, s, find_autolink);
  s = mask_all(&m, s, find_allowed_html);
  s = replace_all(s, find_bare_reference, emit_bare_reference, ctx);
  s = mask_restore(&m, s);
  som_strlist_free(&m.parts);
  return s;
}

char *spec_link_value_references(const char *markdown,
                                 SpecValueAnchorOf anchor_of, void *ctx) {
  SomStrList lines;
  split_lines(markdown, &lines);
  int *kinds = classify(&lines);
  LinkCtx lc = {anchor_of, ctx};
  SomStrList out;
  each_prose_run(&lines, kinds, link_run, &lc, &out);
  char *joined = som_strlist_join(&out, "\n");
  som_strlist_free(&out);
  som_strlist_free(&lines);
  free(kinds);
  return joined;
}

/* ---- the section ids prose names -----------------------------------------
 */

/* `\[([A-Za-z0-9][A-Za-z0-9_.\-]*)(\d+)`: a link whose destination the
 * masks hold, `[text` and the placeholder (group 2 its index). */
static int find_masked_link(const char *s, size_t len, size_t from, Match *m) {
  for (size_t i = from; i + 1 < len; i++) {
    if (s[i] != '[' || (!is_alpha(s[i + 1]) && !is_digit(s[i + 1])))
      continue;
    size_t k = i + 2;
    while (k < len && is_name_char(s[k]))
      k++;
    if (k + 3 > len || strncmp(s + k, MASK_OPEN, 3) != 0)
      continue;
    size_t e = k + 3;
    while (e < len && is_digit(s[e]))
      e++;
    if (e == k + 3 || e + 3 > len || strncmp(s + e, MASK_CLOSE, 3) != 0)
      continue;
    m->st = i;
    m->en = e + 3;
    m->g1s = i + 1;
    m->g1e = k;
    m->g2s = k + 3;
    m->g2e = e;
    return 1;
  }
  return 0;
}

/* The end of a run of code points of `s` from `i` up to `end` that are no
 * white space and none of `stops` (ASCII). */
static size_t run_outside(const char *s, size_t i, size_t end,
                          const char *stops) {
  while (i < end) {
    size_t n = 1;
    unsigned long c = cp_at(s, end, i, &n);
    if (js_ws(c) || (c < 0x80 && strchr(stops, (int)c) != NULL))
      break;
    i += n;
  }
  return i;
}

/* `^\]\(([^#()\s]+)#([^()\s]+)\)$`: a masked link destination whose file
 * part is not empty; its file (owned) in `*file`. */
static int other_document_destination(const char *d, char **file) {
  size_t len = strlen(d);
  if (len < 4 || d[0] != ']' || d[1] != '(' || d[len - 1] != ')')
    return 0;
  size_t end = len - 1;
  size_t hash = run_outside(d, 2, end, "#()");
  if (hash == 2 || hash >= end || d[hash] != '#')
    return 0;
  size_t anchor_end = run_outside(d, hash + 1, end, "()");
  if (anchor_end == hash + 1 || anchor_end != end)
    return 0;
  *file = som_strdup_n(d + 2, hash - 2);
  return 1;
}

static int is_upper_or_digit(char c) {
  return (c >= 'A' && c <= 'Z') || is_digit(c);
}

/* `(?<![A-Za-z0-9_\-\[/#.:])([A-Z][A-Z0-9]*(?:-[A-Z0-9]+)+)(?![A-Za-z0-9_\-])`:
 * a section-id shaped word outside brackets. The greedy segments can only end
 * where the run of capitals, digits and hyphens does, so the one end tried is
 * the longest. */
static int find_bare_section_id(const char *s, size_t len, size_t from,
                                Match *m) {
  for (size_t i = from; i < len; i++) {
    if (s[i] < 'A' || s[i] > 'Z')
      continue;
    if (i > 0) {
      char b = s[i - 1];
      if (is_alpha(b) || is_digit(b) || b == '_' || b == '-' || b == '[' ||
          b == '/' || b == '#' || b == '.' || b == ':')
        continue;
    }
    size_t k = i + 1;
    while (k < len && is_upper_or_digit(s[k]))
      k++;
    size_t segments = 0;
    while (k + 1 < len && s[k] == '-' && is_upper_or_digit(s[k + 1])) {
      k += 2;
      while (k < len && is_upper_or_digit(s[k]))
        k++;
      segments++;
    }
    if (segments == 0)
      continue;
    char a = k < len ? s[k] : '\0';
    if (is_alpha(a) || is_digit(a) || a == '_' || a == '-')
      continue;
    m->st = i;
    m->en = k;
    m->g1s = i;
    m->g1e = k;
    return 1;
  }
  return 0;
}

/* Pushes group 1 of every match of `find` over `s` to `out`. */
static void push_groups(const char *s, Finder find, SomStrList *out) {
  size_t len = strlen(s);
  size_t pos = 0;
  Match m;
  while (pos <= len && find(s, len, pos, &m)) {
    som_strlist_push(out, som_strdup_n(s + m.g1s, m.g1e - m.g1s));
    pos = m.en > m.st ? m.en : m.st + 1;
  }
}

/* The ids one run of prose lines names, added to `out`. */
static void prose_run_references(const char *text, SpecProseReferences *out) {
  Masks m;
  som_strlist_init(&m.parts);
  char *s = mask_literals_head(text, &m);
  s = mask_all(&m, s, find_link_destination);
  s = mask_all(&m, s, find_autolink);
  s = mask_all(&m, s, find_allowed_html);
  push_groups(s, find_bare_reference, &out->same_document);
  size_t len = strlen(s);
  size_t pos = 0;
  Match x;
  while (pos <= len && find_masked_link(s, len, pos, &x)) {
    size_t index = 0;
    for (size_t k = x.g2s; k < x.g2e && index <= m.parts.len; k++)
      index = index * 10 + (size_t)(s[k] - '0');
    char *file = NULL;
    /* `](<file>#<anchor>)`: a file before the hash names another document. */
    if (index < m.parts.len &&
        other_document_destination(m.parts.items[index], &file)) {
      som_strlist_push(&out->link_ids, som_strdup_n(s + x.g1s, x.g1e - x.g1s));
      som_strlist_push(&out->link_files, file);
    }
    pos = x.en;
  }
  push_groups(s, find_bare_section_id, &out->bare);
  free(s);
  som_strlist_free(&m.parts);
}

void spec_prose_references(const char *value, SpecProseReferences *out) {
  som_strlist_init(&out->same_document);
  som_strlist_init(&out->bare);
  som_strlist_init(&out->link_ids);
  som_strlist_init(&out->link_files);
  SomStrList lines;
  split_lines(value, &lines);
  int *kinds = classify(&lines);
  size_t i = 0;
  while (i < lines.len) {
    if (kinds[i] != LINE_PROSE) {
      i++;
      continue;
    }
    size_t j = i;
    while (j < lines.len && kinds[j] == LINE_PROSE)
      j++;
    SomStrList run;
    som_strlist_init(&run);
    for (size_t k = i; k < j; k++)
      som_strlist_push_copy(&run, lines.items[k]);
    char *text = som_strlist_join(&run, "\n");
    som_strlist_free(&run);
    prose_run_references(text, out);
    free(text);
    i = j;
  }
  free(kinds);
  som_strlist_free(&lines);
}

void spec_prose_references_free(SpecProseReferences *r) {
  som_strlist_free(&r->same_document);
  som_strlist_free(&r->bare);
  som_strlist_free(&r->link_ids);
  som_strlist_free(&r->link_files);
}

int spec_prose_field_is_embedded(const SpecField *field) {
  return is_embedded(field);
}
