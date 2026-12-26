/* spec_value_markdown — the canonical form of Markdown inside a value (SOM
 * §11.3); see include/spec_value_markdown.hpp. Each Dart regular expression
 * is a scanner here, named after it and quoted above it. */
#include "spec_value_markdown.hpp"

#include <algorithm>
#include <cstddef>
#include <cstring>
#include <string>
#include <vector>

#include "spec_markdown_table.hpp"
#include "spec_prose_references_internal.hpp"

namespace som {
namespace {

/* ---- code points --------------------------------------------------------- */

/* The Unicode letters and numbers (`[\p{L}\p{N}]`), as the Dart SDK's regular
 * expressions read them: inclusive code point ranges, ascending. */
const unsigned long kLetterNumberRanges[][2] = {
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

bool isLetterOrNumber(unsigned long c) {
  std::size_t lo = 0;
  std::size_t hi = sizeof(kLetterNumberRanges) / sizeof(kLetterNumberRanges[0]);
  while (lo < hi) {
    const std::size_t mid = (lo + hi) / 2;
    if (c < kLetterNumberRanges[mid][0])
      hi = mid;
    else if (c > kLetterNumberRanges[mid][1])
      lo = mid + 1;
    else
      return true;
  }
  return false;
}

/* JavaScript's `\s` (Dart's regular expressions). */
bool jsSpace(unsigned long c) {
  return (c >= 0x09 && c <= 0x0D) || c == 0x20 || c == 0xA0 || c == 0x1680 ||
         (c >= 0x2000 && c <= 0x200A) || c == 0x2028 || c == 0x2029 ||
         c == 0x202F || c == 0x205F || c == 0x3000 || c == 0xFEFF;
}

/* The white space Dart's `String.trim` removes. */
bool dartSpace(unsigned long c) { return jsSpace(c) || c == 0x85; }

/* The byte at `i`, `'\0'` past the end. */
char at(const std::string& s, std::size_t i) {
  return i < s.size() ? s[i] : '\0';
}

/* The code point at `s[i]` (`i < s.size()`), its byte length in `n`.
 * Malformed bytes read as themselves, one byte at a time. */
unsigned long cpAt(const std::string& s, std::size_t i, std::size_t& n) {
  auto b = [&](std::size_t k) {
    return static_cast<unsigned long>(static_cast<unsigned char>(s[i + k]));
  };
  const std::size_t left = s.size() - i;
  unsigned long c = b(0);
  n = 1;
  auto cont = [&](std::size_t k) { return (b(k) & 0xC0) == 0x80; };
  if (c >= 0xF0 && c < 0xF8 && left >= 4 && cont(1) && cont(2) && cont(3)) {
    c = ((c & 0x07UL) << 18) | ((b(1) & 0x3FUL) << 12) |
        ((b(2) & 0x3FUL) << 6) | (b(3) & 0x3FUL);
    n = 4;
  } else if (c >= 0xE0 && c < 0xF0 && left >= 3 && cont(1) && cont(2)) {
    c = ((c & 0x0FUL) << 12) | ((b(1) & 0x3FUL) << 6) | (b(2) & 0x3FUL);
    n = 3;
  } else if (c >= 0xC0 && c < 0xE0 && left >= 2 && cont(1)) {
    c = ((c & 0x1FUL) << 6) | (b(1) & 0x3FUL);
    n = 2;
  }
  return c;
}

/* The code point that ends at `s[i]` (`i > 0`). */
unsigned long cpBefore(const std::string& s, std::size_t i) {
  std::size_t st = i - 1;
  std::size_t back = 0;
  while (st > 0 && back < 3 &&
         (static_cast<unsigned char>(s[st]) & 0xC0) == 0x80) {
    st--;
    back++;
  }
  std::size_t n;
  const unsigned long c = cpAt(s, st, n);
  if (st + n != i)
    return static_cast<unsigned char>(s[i - 1]);
  return c;
}

/* `s.trim()`, Dart semantics. */
std::string trim(const std::string& s) {
  std::size_t i = 0, first = 0, last = 0;
  bool any = false;
  while (i < s.size()) {
    std::size_t n;
    const unsigned long c = cpAt(s, i, n);
    if (!dartSpace(c)) {
      if (!any)
        first = i;
      any = true;
      last = i + n;
    }
    i += n;
  }
  return any ? s.substr(first, last - first) : std::string();
}

bool blank(const std::string& s) { return trim(s).empty(); }

bool startsWith(const std::string& s, const std::string& p) {
  return s.compare(0, p.size(), p) == 0;
}

/* The first `needle` in `s` from `from`, or `s.size()` when none. */
std::size_t findSub(const std::string& s, std::size_t from,
                    const std::string& needle) {
  const std::size_t hit =
      from > s.size() ? std::string::npos : s.find(needle, from);
  return hit == std::string::npos ? s.size() : hit;
}

std::vector<std::string> splitLines(const std::string& s) {
  std::vector<std::string> out;
  std::size_t st = 0;
  for (;;) {
    const std::size_t p = s.find('\n', st);
    if (p == std::string::npos) {
      out.push_back(s.substr(st));
      return out;
    }
    out.push_back(s.substr(st, p - st));
    st = p + 1;
  }
}

std::string joinLines(const std::vector<std::string>& lines) {
  std::string out;
  for (std::size_t i = 0; i < lines.size(); i++) {
    if (i > 0)
      out += '\n';
    out += lines[i];
  }
  return out;
}

/* ---- matches and the replace driver --------------------------------------
 */

/* One match: its bounds and up to two groups (bounds into the input). */
struct Match {
  std::size_t st = 0, en = 0;
  std::size_t g1s = 0, g1e = 0, g2s = 0, g2e = 0;
};

/* The leftmost match in `s` from `from`; false when none. */
using Finder = bool (*)(const std::string& s, std::size_t from, Match& m);

/* `s` with every match of `find` replaced by what `emit` writes, matches
 * searched left to right after the previous one. */
std::string
replaceAll(const std::string& s, Finder find,
           const std::function<void(std::string&, const Match&)>& emit) {
  std::string out;
  std::size_t pos = 0;
  Match m;
  while (pos <= s.size() && find(s, pos, m)) {
    out.append(s, pos, m.st - pos);
    emit(out, m);
    pos = m.en;
  }
  if (pos < s.size())
    out.append(s, pos, std::string::npos);
  return out;
}

/* ---- masks ---------------------------------------------------------------
 */

/* U+E000 and U+E001, the masked part's delimiters, in UTF-8. */
const std::string kMaskOpen = "\xEE\x80\x80";
const std::string kMaskClose = "\xEE\x80\x81";

struct Masks {
  std::vector<std::string> parts;

  /* The placeholder of a new masked part `s`. */
  std::string mask(const std::string& s) {
    parts.push_back(s);
    return kMaskOpen + std::to_string(parts.size() - 1) + kMaskClose;
  }

  /* `s` with every match of `find` masked. */
  std::string maskAll(const std::string& s, Finder find) {
    return replaceAll(s, find, [&](std::string& out, const Match& m) {
      out += mask(s.substr(m.st, m.en - m.st));
    });
  }

  std::string restore(const std::string& s);
};

/* `(\d+)`. */
bool findPlaceholder(const std::string& s, std::size_t from, Match& m) {
  for (std::size_t i = findSub(s, from, kMaskOpen); i < s.size();
       i = findSub(s, i + 1, kMaskOpen)) {
    std::size_t k = i + 3;
    while (k < s.size() && s[k] >= '0' && s[k] <= '9')
      k++;
    if (k > i + 3 && s.compare(k, 3, kMaskClose) == 0) {
      m.st = i;
      m.en = k + 3;
      m.g1s = i + 3;
      m.g1e = k;
      return true;
    }
  }
  return false;
}

/* `s` with every masked part put back, until none is left. */
std::string Masks::restore(const std::string& s) {
  std::string out = s;
  Match x;
  while (findPlaceholder(out, 0, x)) {
    const std::string before = out;
    out = replaceAll(
        before, findPlaceholder, [&](std::string& o, const Match& m) {
          std::size_t index = 0;
          for (std::size_t i = m.g1s; i < m.g1e && index <= parts.size(); i++)
            index = index * 10 + static_cast<std::size_t>(before[i] - '0');
          if (index < parts.size())
            o += parts[index];
          else
            o.append(before, m.st, m.en - m.st);
        });
    if (out == before)
      break;
  }
  return out;
}

/* ---- the inline patterns -------------------------------------------------
 */

/* `\\[!-/:-@\[-`{-~]`: a backslash escape. */
bool findEscape(const std::string& s, std::size_t from, Match& m) {
  for (std::size_t i = from; i + 1 < s.size(); i++) {
    if (s[i] != '\\')
      continue;
    const char c = s[i + 1];
    if ((c >= '!' && c <= '/') || (c >= ':' && c <= '@') ||
        (c >= '[' && c <= '`') || (c >= '{' && c <= '~')) {
      m.st = i;
      m.en = i + 2;
      return true;
    }
  }
  return false;
}

/* `<open>[\s\S]*?<close>` (both three bytes). */
bool findDelimited(const std::string& s, std::size_t from,
                   const std::string& open, const std::string& close,
                   Match& m) {
  const std::size_t i = findSub(s, from, open);
  if (i >= s.size())
    return false;
  const std::size_t k = findSub(s, i + 3, close);
  if (k >= s.size())
    return false;
  m.st = i;
  m.en = k + 3;
  return true;
}

bool findInsertion(const std::string& s, std::size_t from, Match& m) {
  return findDelimited(s, from, "{++", "++}", m);
}
bool findDeletion(const std::string& s, std::size_t from, Match& m) {
  return findDelimited(s, from, "{--", "--}", m);
}
bool findSubstitution(const std::string& s, std::size_t from, Match& m) {
  return findDelimited(s, from, "{~~", "~~}", m);
}
bool findHighlight(const std::string& s, std::size_t from, Match& m) {
  return findDelimited(s, from, "{==", "==}", m);
}
bool findComment(const std::string& s, std::size_t from, Match& m) {
  return findDelimited(s, from, "{>>", "<<}", m);
}

/* `\{[@#][^}\n]*\}`: an attribution or change-item token. */
bool findToken(const std::string& s, std::size_t from, Match& m) {
  for (std::size_t i = from; i + 1 < s.size(); i++) {
    if (s[i] != '{' || (s[i + 1] != '@' && s[i + 1] != '#'))
      continue;
    std::size_t k = i + 2;
    while (k < s.size() && s[k] != '}' && s[k] != '\n')
      k++;
    if (k < s.size() && s[k] == '}') {
      m.st = i;
      m.en = k + 1;
      return true;
    }
  }
  return false;
}

const Finder kReviewMarks[] = {findInsertion, findDeletion, findSubstitution,
                               findHighlight, findComment,  findToken};

bool notParenLine(char c) { return c != '(' && c != ')' && c != '\n'; }

/* `\((?:->|<-|<~) [^()\n]*(?:\([^()\n]*\)[^()\n]*)*\)`: a citation shape. */
bool findCitation(const std::string& s, std::size_t from, Match& m) {
  for (std::size_t i = from; i + 3 < s.size(); i++) {
    if (s[i] != '(' || s[i + 3] != ' ')
      continue;
    if (s.compare(i + 1, 2, "->") != 0 && s.compare(i + 1, 2, "<-") != 0 &&
        s.compare(i + 1, 2, "<~") != 0)
      continue;
    std::size_t k = i + 4;
    for (;;) {
      while (k < s.size() && notParenLine(s[k]))
        k++;
      if (k >= s.size() || s[k] == '\n')
        break;
      if (s[k] == ')') {
        m.st = i;
        m.en = k + 1;
        return true;
      }
      k++; // '('
      while (k < s.size() && notParenLine(s[k]))
        k++;
      if (k >= s.size() || s[k] != ')')
        break;
      k++;
    }
  }
  return false;
}

/* `<open>[^<stop>\n]*<stop>` for two-byte `open`: span attributes
 * (`]{`…`}`) and link destinations (`](`…`)`). */
bool findBracketed(const std::string& s, std::size_t from,
                   const std::string& open, char stop, Match& m) {
  for (std::size_t i = findSub(s, from, open); i < s.size();
       i = findSub(s, i + 1, open)) {
    std::size_t k = i + 2;
    while (k < s.size() && s[k] != stop && s[k] != '\n')
      k++;
    if (k < s.size() && s[k] == stop) {
      m.st = i;
      m.en = k + 1;
      return true;
    }
  }
  return false;
}

bool findSpanAttributes(const std::string& s, std::size_t from, Match& m) {
  return findBracketed(s, from, "]{", '}', m);
}

bool findLinkDestination(const std::string& s, std::size_t from, Match& m) {
  return findBracketed(s, from, "](", ')', m);
}

/* `\[([^\[\]\n]+)\]\(#([^()\s]+)\)`: a link to a heading of this document. */
bool findSameDocumentLink(const std::string& s, std::size_t from, Match& m) {
  for (std::size_t i = from; i < s.size(); i++) {
    if (s[i] != '[')
      continue;
    std::size_t k = i + 1;
    while (k < s.size() && s[k] != '[' && s[k] != ']' && s[k] != '\n')
      k++;
    if (k == i + 1 || k + 2 >= s.size() || s[k] != ']' || s[k + 1] != '(' ||
        s[k + 2] != '#')
      continue;
    std::size_t q = k + 3;
    while (q < s.size()) {
      std::size_t n;
      const unsigned long c = cpAt(s, q, n);
      if (c == '(' || c == ')' || jsSpace(c))
        break;
      q += n;
    }
    if (q == k + 3 || q >= s.size() || s[q] != ')')
      continue;
    m.st = i;
    m.en = q + 1;
    m.g1s = i + 1;
    m.g1e = k;
    m.g2s = k + 3;
    m.g2e = q;
    return true;
  }
  return false;
}

bool isAlpha(char c) {
  return (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z');
}
bool isDigit(char c) { return c >= '0' && c <= '9'; }

/* The end of a run of code points that are no white space and none of
 * `stops` (ASCII), from `i`. */
std::size_t runNot(const std::string& s, std::size_t i,
                   const std::string& stops) {
  while (i < s.size()) {
    std::size_t n;
    const unsigned long c = cpAt(s, i, n);
    if (jsSpace(c) ||
        (c < 0x80 && stops.find(static_cast<char>(c)) != std::string::npos))
      break;
    i += n;
  }
  return i;
}

/* `<(?:[A-Za-z][A-Za-z0-9+.\-]{1,31}:[^\s<>]*|[^\s<>@]+@[^\s<>@]+)>`. */
bool findAutolink(const std::string& s, std::size_t from, Match& m) {
  for (std::size_t i = from; i < s.size(); i++) {
    if (s[i] != '<')
      continue;
    const std::size_t j = i + 1;
    if (j < s.size() && isAlpha(s[j])) {
      std::size_t r = j + 1;
      while (r < s.size() && (isAlpha(s[r]) || isDigit(s[r]) || s[r] == '+' ||
                              s[r] == '.' || s[r] == '-'))
        r++;
      const std::size_t run = r - (j + 1);
      if (run >= 1 && run <= 31 && at(s, r) == ':') {
        const std::size_t q = runNot(s, r + 1, "<>");
        if (at(s, q) == '>') {
          m.st = i;
          m.en = q + 1;
          return true;
        }
      }
    }
    const std::size_t a = runNot(s, j, "<>@");
    if (a > j && at(s, a) == '@') {
      const std::size_t b = runNot(s, a + 1, "<>@");
      if (b > a + 1 && at(s, b) == '>') {
        m.st = i;
        m.en = b + 1;
        return true;
      }
    }
  }
  return false;
}

/* Whether `s[i]` starts `name`, any case (ASCII). */
bool ciPrefix(const std::string& s, std::size_t i, const std::string& name) {
  if (i + name.size() > s.size())
    return false;
  for (std::size_t k = 0; k < name.size(); k++) {
    char c = s[i + k];
    if (c >= 'A' && c <= 'Z')
      c = static_cast<char>(c - 'A' + 'a');
    if (c != name[k])
      return false;
  }
  return true;
}

/* `<!--[\s\S]*?-->|</?(?:a|br|details|summary)(?:\s[^<>]*)?/?>`, any case. */
bool findAllowedHtml(const std::string& s, std::size_t from, Match& m) {
  static const char* const kNames[] = {"a", "br", "details", "summary"};
  for (std::size_t i = from; i < s.size(); i++) {
    if (s[i] != '<')
      continue;
    if (s.compare(i, 4, "<!--") == 0) {
      const std::size_t k = findSub(s, i + 4, "-->");
      if (k < s.size()) {
        m.st = i;
        m.en = k + 3;
        return true;
      }
    }
    std::size_t j = i + 1;
    if (at(s, j) == '/')
      j++;
    for (const char* name : kNames) {
      if (!ciPrefix(s, j, name))
        continue;
      const std::size_t q = j + std::string(name).size();
      std::size_t n = 0;
      if (q < s.size() && jsSpace(cpAt(s, q, n))) {
        std::size_t k = q + n;
        while (k < s.size() && s[k] != '<' && s[k] != '>')
          k++;
        if (at(s, k) == '>') {
          m.st = i;
          m.en = k + 1;
          return true;
        }
        continue;
      }
      if (at(s, q) == '/' && at(s, q + 1) == '>') {
        m.st = i;
        m.en = q + 2;
        return true;
      }
      if (at(s, q) == '>') {
        m.st = i;
        m.en = q + 1;
        return true;
      }
    }
  }
  return false;
}

bool isNameChar(char c) {
  return isAlpha(c) || isDigit(c) || c == '_' || c == '.' || c == '-';
}

/* `(?<![\]\p{L}\p{N}])<([A-Za-z][A-Za-z0-9_.\-]*(?: [A-Za-z0-9_.\-]+)*)>`. */
bool findPlaceholderTag(const std::string& s, std::size_t from, Match& m) {
  for (std::size_t i = from; i + 1 < s.size(); i++) {
    if (s[i] != '<' || !isAlpha(s[i + 1]))
      continue;
    if (i > 0) {
      const unsigned long p = cpBefore(s, i);
      if (p == ']' || isLetterOrNumber(p))
        continue;
    }
    std::size_t k = i + 2;
    while (k < s.size() && isNameChar(s[k]))
      k++;
    while (k + 1 < s.size() && s[k] == ' ' && isNameChar(s[k + 1])) {
      k++;
      while (k < s.size() && isNameChar(s[k]))
        k++;
    }
    if (at(s, k) == '>') {
      m.st = i;
      m.en = k + 1;
      m.g1s = i + 1;
      m.g1e = k;
      return true;
    }
  }
  return false;
}

/* `(?<![\w/:.@\-])(?:https?|ftp)://[^\s<>]+`. */
bool findBareUrl(const std::string& s, std::size_t from, Match& m) {
  for (std::size_t i = from; i < s.size(); i++) {
    std::size_t k;
    if (s.compare(i, 8, "https://") == 0)
      k = i + 8;
    else if (s.compare(i, 7, "http://") == 0)
      k = i + 7;
    else if (s.compare(i, 6, "ftp://") == 0)
      k = i + 6;
    else
      continue;
    if (i > 0) {
      const char p = s[i - 1];
      if (isAlpha(p) || isDigit(p) || p == '_' || p == '/' || p == ':' ||
          p == '.' || p == '@' || p == '-')
        continue;
    }
    std::size_t e = k;
    while (e < s.size()) {
      std::size_t n;
      const unsigned long c = cpAt(s, e, n);
      if (jsSpace(c) || c == '<' || c == '>' || c == 0xE000 || c == 0xE001)
        break;
      e += n;
    }
    if (e == k)
      continue;
    m.st = i;
    m.en = e;
    return true;
  }
  return false;
}

/* Whether `url` holds a mark of a schematic URL: an ellipsis `…` or a
 * `{placeholder}` brace (`[…{}]`). */
bool isSchematicUrl(const std::string& url) {
  return url.find('{') != std::string::npos ||
         url.find('}') != std::string::npos ||
         url.find("\xE2\x80\xA6") != std::string::npos;
}

/* The length of the scheme prefix `(?:https?|ftp)://` at the start of `s`, 0
 * for none. */
std::size_t urlSchemeLength(const std::string& s) {
  if (s.compare(0, 8, "https://") == 0)
    return 8;
  if (s.compare(0, 7, "http://") == 0)
    return 7;
  if (s.compare(0, 6, "ftp://") == 0)
    return 6;
  return 0;
}

/* Whether `s` is `(?:https?|ftp)://[^\s<>`]+` as a whole, the class also
 * refusing `…`, `{` and `}` when `schematic` is set. */
bool isOneUrl(const std::string& s, bool schematic) {
  const std::size_t k = urlSchemeLength(s);
  if (k == 0 || k == s.size())
    return false;
  for (std::size_t i = k; i < s.size();) {
    std::size_t n;
    const unsigned long c = cpAt(s, i, n);
    if (jsSpace(c) || c == '<' || c == '>' || c == '`')
      return false;
    if (schematic && (c == 0x2026 || c == '{' || c == '}'))
      return false;
    i += n;
  }
  return true;
}

/* A bare URL without the punctuation that ends its sentence (GFM's autolink
 * rule): trailing `.,:;!?'"*_` and a `)` the URL does not open. The URL's
 * length. */
std::size_t trimUrl(const std::string& url) {
  std::size_t end = url.size();
  while (end > 0) {
    const char c = url[end - 1];
    if (std::string(".,:;!?'\"*_").find(c) != std::string::npos) {
      end--;
      continue;
    }
    if (c == ')') {
      const auto open = std::count(url.begin(), url.begin() + end, '(');
      const auto close = std::count(url.begin(), url.begin() + end, ')');
      if (close > open) {
        end--;
        continue;
      }
    }
    break;
  }
  return end;
}

/* Whether no letter, number or `_` stands at `s[i]` (`(?![\p{L}\p{N}_])`). */
bool noWordAt(const std::string& s, std::size_t i) {
  if (i >= s.size())
    return true;
  std::size_t n;
  const unsigned long c = cpAt(s, i, n);
  return c != '_' && !isLetterOrNumber(c);
}

/* `(?<![\p{L}\p{N}_])_{n}(?![\s_])([^\n]*?[^\s_])_{n}(?![\p{L}\p{N}_])` for
 * `n` underscores: `__strong__` (2) and `_emphasis_` (1). */
bool findUnderscored(const std::string& s, std::size_t from, std::size_t n,
                     Match& m) {
  for (std::size_t i = from; i + n < s.size(); i++) {
    if (s[i] != '_' || (n == 2 && s[i + 1] != '_'))
      continue;
    if (i > 0) {
      const unsigned long p = cpBefore(s, i);
      if (p == '_' || isLetterOrNumber(p))
        continue;
    }
    const std::size_t c0 = i + n;
    std::size_t w;
    const unsigned long first = cpAt(s, c0, w);
    if (jsSpace(first) || first == '_')
      continue;
    std::size_t k = c0;
    while (k < s.size()) {
      const unsigned long c = cpAt(s, k, w);
      if (c == '\n')
        break;
      k += w;
      // The content [c0, k) ends with `c`.
      if (jsSpace(c) || c == '_')
        continue;
      if (k + n <= s.size() && s[k] == '_' && (n == 1 || s[k + 1] == '_') &&
          noWordAt(s, k + n)) {
        m.st = i;
        m.en = k + n;
        m.g1s = c0;
        m.g1e = k;
        return true;
      }
    }
  }
  return false;
}

bool findStrong(const std::string& s, std::size_t from, Match& m) {
  return findUnderscored(s, from, 2, m);
}

bool findEmphasis(const std::string& s, std::size_t from, Match& m) {
  return findUnderscored(s, from, 1, m);
}

/* Masks every code span (CommonMark: a backtick run closed by the next run of
 * the same length); an unclosed run and an escaped backtick stay text. */
std::string maskCodeSpans(const std::string& s, Masks& m) {
  std::string b;
  std::size_t i = 0;
  while (i < s.size()) {
    // A backslash escape outside a code span: an escaped backtick opens none.
    if (s[i] == '\\' && i + 1 < s.size()) {
      b.append(s, i, 2);
      i += 2;
      continue;
    }
    if (s[i] != '`') {
      b += s[i++];
      continue;
    }
    std::size_t n = i;
    while (n < s.size() && s[n] == '`')
      n++;
    const std::size_t run = n - i;
    std::size_t k = n;
    std::size_t close = std::string::npos;
    while (k < s.size()) {
      if (s[k] != '`') {
        k++;
        continue;
      }
      std::size_t e = k;
      while (e < s.size() && s[e] == '`')
        e++;
      if (e - k == run) {
        close = e;
        break;
      }
      k = e;
    }
    if (close == std::string::npos) {
      b.append(s, i, n - i);
      i = n;
    } else {
      b += m.mask(s.substr(i, close - i));
      i = close;
    }
  }
  return b;
}

/* `text` with what the normalizer never touches inline masked in `m`: code
 * spans, escapes, review marks and tokens, citation shapes, span attributes. */
std::string maskLiteralsHead(const std::string& text, Masks& m) {
  std::string s = maskCodeSpans(text, m);
  s = m.maskAll(s, findEscape);
  for (Finder f : kReviewMarks)
    s = m.maskAll(s, f);
  s = m.maskAll(s, findCitation);
  s = m.maskAll(s, findSpanAttributes);
  return s;
}

/* The inline rules over one run of prose lines. */
std::string normalizeInline(const std::string& text) {
  Masks m;
  std::string s = maskLiteralsHead(text, m);
  // A reference to a section of this document is its id in brackets.
  {
    const std::string in = s;
    s = replaceAll(
        in, findSameDocumentLink, [&](std::string& out, const Match& x) {
          const std::string id = in.substr(x.g1s, x.g1e - x.g1s);
          const std::string anchor = in.substr(x.g2s, x.g2e - x.g2s);
          const std::size_t slash = anchor.rfind('/');
          const std::string last =
              slash == std::string::npos ? anchor : anchor.substr(slash + 1);
          out += last == id ? "[" + id + "]" : in.substr(x.st, x.en - x.st);
        });
  }
  s = m.maskAll(s, findLinkDestination);
  s = m.maskAll(s, findAutolink);
  s = m.maskAll(s, findAllowedHtml);
  {
    const std::string in = s;
    s = replaceAll(in, findPlaceholderTag,
                   [&](std::string& out, const Match& x) {
                     out += "{" + in.substr(x.g1s, x.g1e - x.g1s) + "}";
                   });
  }
  {
    const std::string in = s;
    s = replaceAll(in, findBareUrl, [&](std::string& out, const Match& x) {
      const std::string all = in.substr(x.st, x.en - x.st);
      const std::size_t url = trimUrl(all);
      // A schematic URL (`https://…/t/{slug}`) names no address: an autolink
      // would link to nothing, so it is left for the author (a code span).
      if (isSchematicUrl(all.substr(0, url))) {
        out += all;
        return;
      }
      out += m.mask("<" + all.substr(0, url) + ">");
      out += all.substr(url);
    });
  }
  for (const auto& rule : {std::pair<Finder, std::string>{findStrong, "**"},
                           std::pair<Finder, std::string>{findEmphasis, "*"}}) {
    const std::string& delim = rule.second;
    const std::string in = s;
    s = replaceAll(in, rule.first, [&](std::string& out, const Match& x) {
      const std::string g = in.substr(x.g1s, x.g1e - x.g1s);
      out += g.find('*') != std::string::npos ? in.substr(x.st, x.en - x.st)
                                              : delim + g + delim;
    });
  }
  return m.restore(s);
}

/* ---- lines ---------------------------------------------------------------
 */

/* What a line of a value is, for the normalizer. */
enum class Kind {
  Prose, // text the normalizer writes canonically
  Code,  // a fence line or a line inside fenced code
  Quote, // a blockquote line
  Div,   // a reading-notation div fence, or a codec div's line
};

/* The leading spaces of `s`, when at most three; -1 otherwise. */
long lead3(const std::string& s) {
  long n = 0;
  while (at(s, static_cast<std::size_t>(n)) == ' ')
    n++;
  return n <= 3 ? n : -1;
}

/* Whether `s` from `i` is JavaScript white space to its end. */
bool wsToEnd(const std::string& s, std::size_t i) {
  while (i < s.size()) {
    std::size_t n;
    if (!jsSpace(cpAt(s, i, n)))
      return false;
    i += n;
  }
  return true;
}

/* `s` from `i` past JavaScript white space. */
std::size_t skipWs(const std::string& s, std::size_t i) {
  while (i < s.size()) {
    std::size_t n;
    if (!jsSpace(cpAt(s, i, n)))
      break;
    i += n;
  }
  return i;
}

/* `^ {0,3}:{3,}`: the end of the colons, 0 when none. */
std::size_t divFence(const std::string& s) {
  const long n = lead3(s);
  if (n < 0)
    return 0;
  std::size_t k = static_cast<std::size_t>(n);
  while (at(s, k) == ':')
    k++;
  return k - static_cast<std::size_t>(n) >= 3 ? k : 0;
}

/* `^ {0,3}:{3,}\s*$`. */
bool divClose(const std::string& s) {
  const std::size_t k = divFence(s);
  return k > 0 && wsToEnd(s, k);
}

/* `^ {0,3}:{3,}\s*(?:\{\.(?:refs|records|rejected)(?:[\s}])[^}]*\}?|
 * (?:refs|records|rejected))\s*$`: a div the codec writes. */
bool codecDivOpen(const std::string& s) {
  static const char* const kNames[] = {"refs", "records", "rejected"};
  std::size_t k = divFence(s);
  if (k == 0)
    return false;
  k = skipWs(s, k);
  if (s.compare(k, 2, "{.") == 0) {
    for (const char* name : kNames) {
      if (!startsWith(s.substr(k + 2), name))
        continue;
      const std::size_t q = k + 2 + std::string(name).size();
      if (q >= s.size())
        return false;
      std::size_t n;
      const unsigned long c = cpAt(s, q, n);
      if (c != '}' && !jsSpace(c))
        return false;
      const std::size_t brace = s.find('}', q + n);
      return brace == std::string::npos || wsToEnd(s, brace + 1);
    }
    return false;
  }
  for (const char* name : kNames) {
    if (startsWith(s.substr(k), name))
      return wsToEnd(s, k + std::string(name).size());
  }
  return false;
}

/* `^ {0,3}>`. */
bool quoteLine(const std::string& s) {
  const long n = lead3(s);
  return n >= 0 && at(s, static_cast<std::size_t>(n)) == '>';
}

/* `^ {0,3}(`{3,}|~{3,})(.*)$`: the fence's character and length, and whether
 * the rest holds a backtick. */
bool fenceOpen(const std::string& s, char& ch, std::size_t& run, bool& tick) {
  const long n = lead3(s);
  if (n < 0)
    return false;
  const char c = at(s, static_cast<std::size_t>(n));
  if (c != '`' && c != '~')
    return false;
  std::size_t k = static_cast<std::size_t>(n);
  while (at(s, k) == c)
    k++;
  if (k - static_cast<std::size_t>(n) < 3)
    return false;
  // `.` stops at a line terminator: the rest holds none.
  for (std::size_t i = k; i < s.size();) {
    std::size_t w;
    const unsigned long u = cpAt(s, i, w);
    if (u == '\r' || u == 0x2028 || u == 0x2029)
      return false;
    i += w;
  }
  ch = c;
  run = k - static_cast<std::size_t>(n);
  tick = s.find('`', k) != std::string::npos;
  return true;
}

/* `^ {0,3}(`{3,}|~{3,})\s*$`. */
bool fenceClose(const std::string& s, char& ch, std::size_t& run) {
  const long n = lead3(s);
  if (n < 0)
    return false;
  const char c = at(s, static_cast<std::size_t>(n));
  if (c != '`' && c != '~')
    return false;
  std::size_t k = static_cast<std::size_t>(n);
  while (at(s, k) == c)
    k++;
  if (k - static_cast<std::size_t>(n) < 3 || !wsToEnd(s, k))
    return false;
  ch = c;
  run = k - static_cast<std::size_t>(n);
  return true;
}

std::vector<Kind> classify(const std::vector<std::string>& lines) {
  std::vector<Kind> kinds;
  char fence = 0;
  std::size_t fenceLen = 0;
  // Inside a div the codec writes (its fences included): the depth of the
  // divs open in it.
  std::size_t codecDiv = 0;
  for (const std::string& line : lines) {
    if (codecDiv > 0) {
      kinds.push_back(Kind::Div);
      if (divClose(line))
        codecDiv--;
      else if (divFence(line) > 0)
        codecDiv++;
      continue;
    }
    if (fence == 0 && codecDivOpen(line)) {
      kinds.push_back(Kind::Div);
      codecDiv = 1;
      continue;
    }
    if (fence != 0) {
      kinds.push_back(Kind::Code);
      char c;
      std::size_t run;
      if (fenceClose(line, c, run) && c == fence && run >= fenceLen)
        fence = 0;
      continue;
    }
    char c;
    std::size_t run;
    bool tick;
    if (fenceOpen(line, c, run, tick) && !(c == '`' && tick)) {
      fence = c;
      fenceLen = run;
      kinds.push_back(Kind::Code);
    } else if (quoteLine(line)) {
      kinds.push_back(Kind::Quote);
    } else if (divFence(line) > 0) {
      kinds.push_back(Kind::Div);
    } else {
      kinds.push_back(Kind::Prose);
    }
  }
  return kinds;
}

/* The prose runs of `lines` through `f`, every other line as written. */
std::vector<std::string>
eachProseRun(const std::vector<std::string>& lines,
             const std::vector<Kind>& kinds,
             const std::function<std::string(const std::string&)>& f) {
  std::vector<std::string> out;
  std::size_t i = 0;
  while (i < lines.size()) {
    if (kinds[i] != Kind::Prose) {
      out.push_back(lines[i++]);
      continue;
    }
    std::size_t j = i;
    while (j < lines.size() && kinds[j] == Kind::Prose)
      j++;
    const std::vector<std::string> run(lines.begin() + static_cast<long>(i),
                                       lines.begin() + static_cast<long>(j));
    for (const std::string& l : splitLines(f(joinLines(run))))
      out.push_back(l);
    i = j;
  }
  return out;
}

/* ---- blocks ----------------------------------------------------------------
 */

struct Line {
  std::string text;
  Kind kind;
};

bool isBlankLine(const Line& l) {
  return l.kind == Kind::Prose && blank(l.text);
}

/* `(?<!\\)\|`: an unescaped pipe. */
bool hasPipe(const std::string& s) {
  for (std::size_t i = 0; i < s.size(); i++) {
    if (s[i] == '|' && (i == 0 || s[i - 1] != '\\'))
      return true;
  }
  return false;
}

/* `^ {0,3}\|?\s*:?-+:?\s*(?:\|\s*:?-+:?\s*)*\|?\s*$`: a delimiter row. */
bool delimiterRow(const std::string& s) {
  std::size_t n = 0;
  while (at(s, n) == ' ')
    n++;
  std::size_t p = (n <= 3 && at(s, n) == '|') ? n + 1 : 0;
  p = skipWs(s, p);
  for (;;) {
    // A cell: `:?-+:?\s*`.
    if (at(s, p) == ':')
      p++;
    const std::size_t dashes = p;
    while (at(s, p) == '-')
      p++;
    if (p == dashes)
      return false;
    if (at(s, p) == ':')
      p++;
    p = skipWs(s, p);
    if (at(s, p) != '|')
      return p == s.size();
    const std::size_t q = skipWs(s, p + 1);
    if (at(s, q) == ':' || at(s, q) == '-') {
      p = q;
      continue;
    }
    return q == s.size();
  }
}

/* Splits a table row on its unescaped pipes, the outer ones dropped. */
std::vector<std::string> cellsOf(const std::string& row) {
  std::string r = trim(row);
  if (startsWith(r, "|"))
    r = r.substr(1);
  if (!r.empty() && r.back() == '|' &&
      !(r.size() >= 2 && r[r.size() - 2] == '\\'))
    r.pop_back();
  std::vector<std::string> cells;
  std::string b;
  for (std::size_t i = 0; i < r.size(); i++) {
    if (r[i] == '\\' && i + 1 < r.size()) {
      b += r[i];
      b += r[i + 1];
      i++;
    } else if (r[i] == '|') {
      cells.push_back(trim(b));
      b.clear();
    } else {
      b += r[i];
    }
  }
  cells.push_back(trim(b));
  return cells;
}

std::string delimiterCell(const std::string& c) {
  return std::string(startsWith(c, ":") ? ":" : "") + "---" +
         (!c.empty() && c.back() == ':' ? ":" : "");
}

std::vector<Line> tables(const std::vector<Line>& ls) {
  std::vector<Line> out;
  std::size_t i = 0;
  while (i < ls.size()) {
    const Line& l = ls[i];
    const bool isTable =
        l.kind == Kind::Prose && hasPipe(l.text) && i + 1 < ls.size() &&
        ls[i + 1].kind == Kind::Prose && hasPipe(ls[i + 1].text) &&
        delimiterRow(ls[i + 1].text) &&
        cellsOf(l.text).size() == cellsOf(ls[i + 1].text).size();
    if (!isTable) {
      out.push_back(ls[i++]);
      continue;
    }
    if (!out.empty() && !isBlankLine(out.back()))
      out.push_back({"", Kind::Prose});
    out.push_back({specMarkdownTableRow(cellsOf(l.text)), Kind::Prose});
    std::vector<std::string> delims;
    for (const std::string& c : cellsOf(ls[i + 1].text))
      delims.push_back(delimiterCell(c));
    out.push_back({specMarkdownTableRow(delims), Kind::Prose});
    std::size_t j = i + 2;
    while (j < ls.size() && ls[j].kind == Kind::Prose && !blank(ls[j].text) &&
           hasPipe(ls[j].text)) {
      out.push_back({specMarkdownTableRow(cellsOf(ls[j].text)), Kind::Prose});
      j++;
    }
    if (j < ls.size() && !isBlankLine(ls[j]))
      out.push_back({"", Kind::Prose});
    i = j;
  }
  return out;
}

/* `^( *)([-*+]|\d{1,9}[.)])( +|$)`: a list item. */
bool listItem(const std::string& s) {
  std::size_t k = 0;
  while (at(s, k) == ' ')
    k++;
  const char c = at(s, k);
  if (c == '-' || c == '*' || c == '+') {
    k++;
  } else {
    const std::size_t d = k;
    while (isDigit(at(s, k)))
      k++;
    if (k == d || k - d > 9 || (at(s, k) != '.' && at(s, k) != ')'))
      return false;
    k++;
  }
  return at(s, k) == ' ' || k >= s.size();
}

/* `^( *)[-*+] +\S`: a bullet item; its indent in `indent`. */
bool bulletItem(const std::string& s, std::size_t& indent) {
  std::size_t k = 0;
  while (at(s, k) == ' ')
    k++;
  const char c = at(s, k);
  if (c != '-' && c != '*' && c != '+')
    return false;
  const std::size_t sp = k + 1;
  std::size_t q = sp;
  while (at(s, q) == ' ')
    q++;
  if (q == sp || q >= s.size())
    return false;
  std::size_t n;
  if (jsSpace(cpAt(s, q, n)))
    return false;
  indent = k;
  return true;
}

/* `^\*\*(?![\s*])([^*\n]*[^\s*])\*\*$`: a bold line; its label in `label`. */
bool boldLine(const std::string& s, std::string& label) {
  if (s.size() < 5 || !startsWith(s, "**") ||
      s.compare(s.size() - 2, 2, "**") != 0)
    return false;
  const std::size_t b = 2, e = s.size() - 2;
  for (std::size_t i = b; i < e; i++) {
    if (s[i] == '*' || s[i] == '\n')
      return false;
  }
  std::size_t n;
  if (jsSpace(cpAt(s, b, n)) || jsSpace(cpBefore(s, e)))
    return false;
  label = s.substr(b, e - b);
  return true;
}

/* Whether `l` can follow a bold line as the paragraph it heads. */
bool isParagraphLine(const Line& l) {
  const std::string& t = l.text;
  return l.kind == Kind::Prose && !blank(t) && !startsWith(t, " ") &&
         !startsWith(t, "**") && !startsWith(t, "|") && !startsWith(t, "\\#") &&
         !startsWith(t, "<") && !listItem(t);
}

std::vector<Line> leadIns(const std::vector<Line>& ls) {
  std::vector<Line> out;
  std::size_t i = 0;
  while (i < ls.size()) {
    const Line& l = ls[i];
    std::string label;
    const bool bold = l.kind == Kind::Prose && boldLine(l.text, label);
    const bool startsBlock = out.empty() || isBlankLine(out.back());
    if (bold && startsBlock) {
      std::size_t j = i + 1;
      if (j < ls.size() && isBlankLine(ls[j]))
        j++;
      if (j < ls.size() && isParagraphLine(ls[j])) {
        const bool stop =
            std::string(".:!?").find(label.back()) == std::string::npos;
        out.push_back({"**" + label + (stop ? "." : "") + "** " + ls[j].text,
                       Kind::Prose});
        i = j + 1;
        continue;
      }
    }
    out.push_back(ls[i++]);
  }
  return out;
}

/* Bullet lists nested by three or four spaces are written with two-space
 * nesting, where that keeps the structure: every line of the list a bullet
 * item, every indent a multiple of the unit, no level skipped. */
std::vector<Line> lists(std::vector<Line> out) {
  std::size_t i = 0;
  while (i < out.size()) {
    std::size_t ind;
    if (out[i].kind != Kind::Prose || !bulletItem(out[i].text, ind)) {
      i++;
      continue;
    }
    std::size_t j = i;
    while (j < out.size() && out[j].kind == Kind::Prose && !blank(out[j].text))
      j++;
    std::vector<std::size_t> indents;
    bool safe = true;
    for (std::size_t k = i; k < j; k++) {
      std::size_t n;
      if (!bulletItem(out[k].text, n)) {
        safe = false;
        break;
      }
      indents.push_back(n);
    }
    std::size_t unit = 0;
    for (std::size_t n : indents) {
      if (n > 0 && (unit == 0 || n < unit))
        unit = n;
    }
    // Four spaces under a two-column bullet still nest; more would read as
    // indented code, so only a unit of three or four is rewritten.
    if (safe && unit > 2 && unit <= 4 && indents.front() == 0) {
      std::size_t level = 0;
      for (std::size_t n : indents) {
        if (n % unit != 0 || n / unit > level + 1)
          safe = false;
        level = n / unit;
      }
      if (safe) {
        for (std::size_t k = 0; k < indents.size(); k++) {
          std::string t;
          for (std::size_t lv = 0; lv < indents[k] / unit; lv++)
            t += "  ";
          out[i + k].text = t + out[i + k].text.substr(indents[k]);
        }
      }
    }
    i = j;
  }
  return out;
}

/* Single blank lines, none at the start or the end; a prose line of white
 * space alone is blank. */
std::vector<std::string> blankLines(const std::vector<Line>& ls) {
  std::vector<std::string> out;
  bool pending = false;
  for (const Line& l : ls) {
    if (isBlankLine(l)) {
      pending = !out.empty();
      continue;
    }
    if (pending)
      out.push_back("");
    pending = false;
    out.push_back(l.text);
  }
  return out;
}

/* Whether `field` holds embedded content (its content type `Embedded`). */
bool isEmbedded(const SpecField* field) {
  if (field == nullptr)
    return false;
  std::string type = field->contentType;
  if (type.empty()) {
    for (const SpecAnnotation& a : field->annotations) {
      if (a.name != "ContentType")
        continue;
      if (const std::string* t = jsonAsStr(a.argument("type")))
        type = *t;
      break;
    }
  }
  return type == "Embedded";
}

/* `(?<![\]!\\])\[([A-Za-z0-9][A-Za-z0-9_.\-]*)\](?![(\[{:])`: a bare
 * reference. */
bool findBareReference(const std::string& s, std::size_t from, Match& m) {
  for (std::size_t i = from; i + 1 < s.size(); i++) {
    if (s[i] != '[')
      continue;
    if (i > 0 && (s[i - 1] == ']' || s[i - 1] == '!' || s[i - 1] == '\\'))
      continue;
    if (!isAlpha(s[i + 1]) && !isDigit(s[i + 1]))
      continue;
    std::size_t k = i + 2;
    while (k < s.size() && isNameChar(s[k]))
      k++;
    if (at(s, k) != ']')
      continue;
    const char after = at(s, k + 1);
    if (after == '(' || after == '[' || after == '{' || after == ':')
      continue;
    m.st = i;
    m.en = k + 1;
    m.g1s = i + 1;
    m.g1e = k;
    return true;
  }
  return false;
}

} // namespace

std::string specNormalizeValueMarkdown(const std::string& text) {
  const std::vector<std::string> lines = splitLines(text);
  const std::vector<Kind> kinds = classify(lines);
  const std::vector<std::string> inl =
      eachProseRun(lines, kinds, normalizeInline);
  std::vector<Line> ls;
  for (std::size_t i = 0; i < inl.size(); i++)
    ls.push_back({inl[i], i < kinds.size() ? kinds[i] : Kind::Prose});
  return joinLines(blankLines(lists(leadIns(tables(ls)))));
}

bool specValueIsMarkdown(const SpecReflection& reflection,
                         const std::string& path,
                         const std::optional<std::string>& field) {
  if (field && *field == "@headline")
    return false;
  const std::optional<SpecResolution> r = reflection.resolve(path);
  if (!r)
    return false;
  if (!field)
    return r->kind != kSpecNodeKindScalar &&
           r->kind != kSpecNodeKindEnumValue &&
           r->kind != kSpecNodeKindListItemScalar && !isEmbedded(r->field);
  if (r->kind != kSpecNodeKindForm || r->field == nullptr)
    return false;
  for (const FormFieldSpec& f : r->field->formFields) {
    if (f.name != *field)
      continue;
    std::string type = f.type;
    type.erase(std::remove(type.begin(), type.end(), '?'), type.end());
    return !f.code && !f.url && f.enumValues.empty() && f.refersTo.empty() &&
           type == "String";
  }
  return false;
}

bool specValueIsUrl(const SpecReflection& reflection, const std::string& path,
                    const std::string& field) {
  const std::optional<SpecResolution> r = reflection.resolve(path);
  if (!r || r->kind != kSpecNodeKindForm || r->field == nullptr)
    return false;
  for (const FormFieldSpec& f : r->field->formFields) {
    if (f.name == field)
      return f.url;
  }
  return false;
}

std::string specUrlAutolink(const std::string& value) {
  return isOneUrl(value, true) ? "<" + value + ">" : value;
}

std::string specNormalizeUrlValue(const std::string& value) {
  const std::string t = trim(value);
  if (t.size() >= 2 && t.front() == '<' && t.back() == '>') {
    const std::string inner = t.substr(1, t.size() - 2);
    if (isOneUrl(inner, false))
      return inner;
  }
  return value;
}

std::string specCanonicalValue(const SpecReflection& reflection,
                               const std::string& path,
                               const std::optional<std::string>& field,
                               const std::string& value) {
  if (specValueIsMarkdown(reflection, path, field))
    return specNormalizeValueMarkdown(value);
  if (field && specValueIsUrl(reflection, path, *field))
    return specNormalizeUrlValue(value);
  return value;
}

SpecDocument specCanonicalValues(const SpecModel& model,
                                 const SpecDocument& doc) {
  SpecDocument out;
  out.loadJson(doc.toJson());
  const SpecReflection reflection(model);
  for (const std::string& path : out.contentPaths()) {
    if (!specValueIsMarkdown(reflection, path))
      continue;
    const std::string v = out.content(path);
    const std::string c = specNormalizeValueMarkdown(v);
    if (c != v)
      out.setContent(path, c);
  }
  for (const std::string& path : out.formPaths()) {
    for (const std::string& field : out.formFieldNames(path)) {
      const std::string v = out.formField(path, field);
      const std::string c = specCanonicalValue(reflection, path, field, v);
      if (c != v)
        out.setFormField(path, field, c);
    }
  }
  return out;
}

std::string specLinkValueReferences(
    const std::string& markdown,
    const std::function<std::optional<std::string>(const std::string&)>&
        anchorOf) {
  const std::vector<std::string> lines = splitLines(markdown);
  const std::vector<Kind> kinds = classify(lines);
  return joinLines(eachProseRun(lines, kinds, [&](const std::string& text) {
    if (text.find('[') == std::string::npos)
      return text;
    Masks m;
    std::string s = maskLiteralsHead(text, m);
    s = m.maskAll(s, findLinkDestination);
    s = m.maskAll(s, findAutolink);
    s = m.maskAll(s, findAllowedHtml);
    const std::string in = s;
    s = replaceAll(in, findBareReference,
                   [&](std::string& out, const Match& x) {
                     const std::string id = in.substr(x.g1s, x.g1e - x.g1s);
                     const std::optional<std::string> anchor = anchorOf(id);
                     out += anchor ? "[" + id + "](#" + *anchor + ")"
                                   : in.substr(x.st, x.en - x.st);
                   });
    return m.restore(s);
  }));
}

namespace {

/* `\[([A-Za-z0-9][A-Za-z0-9_.\-]*)(\d+)`: a link whose destination the
 * masks hold, `[text` and the placeholder (group 2 its index). */
bool findMaskedLink(const std::string& s, std::size_t from, Match& m) {
  for (std::size_t i = from; i + 1 < s.size(); i++) {
    if (s[i] != '[' || (!isAlpha(s[i + 1]) && !isDigit(s[i + 1])))
      continue;
    std::size_t k = i + 2;
    while (k < s.size() && isNameChar(s[k]))
      k++;
    if (s.compare(k, 3, kMaskOpen) != 0)
      continue;
    std::size_t e = k + 3;
    while (e < s.size() && isDigit(s[e]))
      e++;
    if (e == k + 3 || s.compare(e, 3, kMaskClose) != 0)
      continue;
    m.st = i;
    m.en = e + 3;
    m.g1s = i + 1;
    m.g1e = k;
    m.g2s = k + 3;
    m.g2e = e;
    return true;
  }
  return false;
}

/* The end of a run of code points of `s` from `i` up to `end` that are no
 * white space and none of `stops` (ASCII). */
std::size_t runOutside(const std::string& s, std::size_t i, std::size_t end,
                       const char* stops) {
  while (i < end) {
    std::size_t n = 1;
    const unsigned long c = cpAt(s, i, n);
    if (jsSpace(c) || (c < 0x80 && std::strchr(stops, static_cast<int>(c))))
      break;
    i += n;
  }
  return i;
}

/* `^\]\(([^#()\s]+)#([^()\s]+)\)$`: a masked link destination whose file
 * part is not empty; the file in `file`. */
bool otherDocumentDestination(const std::string& d, std::string& file) {
  if (d.size() < 4 || d.compare(0, 2, "](") != 0 || d.back() != ')')
    return false;
  const std::size_t end = d.size() - 1;
  const std::size_t hash = runOutside(d, 2, end, "#()");
  if (hash == 2 || hash >= end || d[hash] != '#')
    return false;
  const std::size_t anchorEnd = runOutside(d, hash + 1, end, "()");
  if (anchorEnd == hash + 1 || anchorEnd != end)
    return false;
  file = d.substr(2, hash - 2);
  return true;
}

bool isUpperOrDigit(char c) { return (c >= 'A' && c <= 'Z') || isDigit(c); }

/* `(?<![A-Za-z0-9_\-\[/#.:])([A-Z][A-Z0-9]*(?:-[A-Z0-9]+)+)(?![A-Za-z0-9_\-])`:
 * a section-id shaped word outside brackets. The greedy segments can only end
 * where the run of capitals, digits and hyphens does, so the one end tried is
 * the longest. */
bool findBareSectionId(const std::string& s, std::size_t from, Match& m) {
  for (std::size_t i = from; i < s.size(); i++) {
    if (s[i] < 'A' || s[i] > 'Z')
      continue;
    if (i > 0) {
      const char b = s[i - 1];
      if (isAlpha(b) || isDigit(b) || b == '_' || b == '-' || b == '[' ||
          b == '/' || b == '#' || b == '.' || b == ':')
        continue;
    }
    std::size_t k = i + 1;
    while (k < s.size() && isUpperOrDigit(s[k]))
      k++;
    std::size_t segments = 0;
    while (k + 1 < s.size() && s[k] == '-' && isUpperOrDigit(s[k + 1])) {
      k += 2;
      while (k < s.size() && isUpperOrDigit(s[k]))
        k++;
      segments++;
    }
    if (segments == 0)
      continue;
    const char a = at(s, k);
    if (isAlpha(a) || isDigit(a) || a == '_' || a == '-')
      continue;
    m.st = i;
    m.en = k;
    m.g1s = i;
    m.g1e = k;
    return true;
  }
  return false;
}

/* Every group 1 of `find` over `s`, matches searched left to right. */
void eachGroup(const std::string& s, Finder find,
               const std::function<void(const Match&)>& f) {
  std::size_t pos = 0;
  Match m;
  while (pos <= s.size() && find(s, pos, m)) {
    f(m);
    pos = m.en > m.st ? m.en : m.st + 1;
  }
}

} // namespace

SpecProseReferences specProseReferences(const std::string& value) {
  SpecProseReferences out;
  const std::vector<std::string> lines = splitLines(value);
  const std::vector<Kind> kinds = classify(lines);
  std::size_t i = 0;
  while (i < lines.size()) {
    if (kinds[i] != Kind::Prose) {
      i++;
      continue;
    }
    std::size_t j = i;
    while (j < lines.size() && kinds[j] == Kind::Prose)
      j++;
    const std::vector<std::string> run(lines.begin() + static_cast<long>(i),
                                       lines.begin() + static_cast<long>(j));
    Masks m;
    std::string s = maskLiteralsHead(joinLines(run), m);
    s = m.maskAll(s, findLinkDestination);
    s = m.maskAll(s, findAutolink);
    s = m.maskAll(s, findAllowedHtml);
    eachGroup(s, findBareReference, [&](const Match& x) {
      out.sameDocument.push_back(s.substr(x.g1s, x.g1e - x.g1s));
    });
    eachGroup(s, findMaskedLink, [&](const Match& x) {
      std::size_t index = 0;
      for (std::size_t k = x.g2s; k < x.g2e && index <= m.parts.size(); k++)
        index = index * 10 + static_cast<std::size_t>(s[k] - '0');
      std::string file;
      // `](<file>#<anchor>)`: a file before the hash names another document.
      if (index < m.parts.size() &&
          otherDocumentDestination(m.parts[index], file))
        out.links.emplace_back(s.substr(x.g1s, x.g1e - x.g1s), file);
    });
    eachGroup(s, findBareSectionId, [&](const Match& x) {
      out.bare.push_back(s.substr(x.g1s, x.g1e - x.g1s));
    });
    i = j;
  }
  return out;
}

bool specProseFieldIsEmbedded(const SpecField* field) {
  return isEmbedded(field);
}

} // namespace som
