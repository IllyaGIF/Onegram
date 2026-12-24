#include "TGWalletCrypto.h"

#include <stdlib.h>
#include <string.h>

#include <openssl/bn.h>
#include <openssl/crypto.h>
#include <openssl/evp.h>
#include <openssl/hmac.h>
#include <openssl/rand.h>
#include <openssl/sha.h>

#define TGWalletCryptoWordCount 2048
#define TGWalletCryptoEntropyLength 16
#define TGWalletCryptoSeedLength 64
#define TGWalletCryptoSeedRounds 2048
#define TGWalletCryptoMinPadding 16
#define TGWalletCryptoMessageIdLength 16
#define TGWalletCryptoBackupPrefixLength 5
#define TGWalletCryptoBackupPayloadLength (TGWalletCryptoBackupPrefixLength + TGWalletCryptoBackupTextLength)
#define TGWalletCryptoEnvelopeWrapperSignature 0x1ea87158u
#define TGWalletCryptoEnvelopeWrapperHeaderLength 16
#define TGWalletCryptoWalletId 0x7fff7f11u
#define TGWalletCryptoWalletCodeLength 24

static const uint8_t TGWalletCryptoBackupPrefix[TGWalletCryptoBackupPrefixLength] = {0x08, 0xdd, 0x90, 0x8b, 0xd7};
static const uint32_t TGWalletCryptoAccountPath[3] = {44, 607, 0};
static const uint8_t TGWalletCryptoWalletCode[TGWalletCryptoWalletCodeLength] = {0xff, 0x00, 0x20, 0x98, 0x21, 0xd7, 0x49, 0x83, 0x08, 0xb9, 0xf2, 0x40, 0xdf, 0x80, 0x85, 0xf8, 0x33, 0xd0, 0xed, 0x1e, 0x20, 0xed, 0x53, 0xd9};
static const char TGWalletCryptoTonProofPrefix[] = "ton-proof-item-v2/";
static const char TGWalletCryptoTonConnectPrefix[] = "ton-connect";

static const char *const TGWalletCryptoWords[TGWalletCryptoWordCount] = {
    "abandon", "ability", "able", "about", "above", "absent", "absorb", "abstract", "absurd", "abuse", "access",
    "accident", "account", "accuse", "achieve", "acid", "acoustic", "acquire", "across", "act", "action", "actor",
    "actress", "actual", "adapt", "add", "addict", "address", "adjust", "admit", "adult", "advance", "advice",
    "aerobic", "affair", "afford", "afraid", "again", "age", "agent", "agree", "ahead", "aim", "air", "airport",
    "aisle", "alarm", "album", "alcohol", "alert", "alien", "all", "alley", "allow", "almost", "alone", "alpha",
    "already", "also", "alter", "always", "amateur", "amazing", "among", "amount", "amused", "analyst", "anchor",
    "ancient", "anger", "angle", "angry", "animal", "ankle", "announce", "annual", "another", "answer", "antenna",
    "antique", "anxiety", "any", "apart", "apology", "appear", "apple", "approve", "april", "arch", "arctic", "area",
    "arena", "argue", "arm", "armed", "armor", "army", "around", "arrange", "arrest", "arrive", "arrow", "art",
    "artefact", "artist", "artwork", "ask", "aspect", "assault", "asset", "assist", "assume", "asthma", "athlete",
    "atom", "attack", "attend", "attitude", "attract", "auction", "audit", "august", "aunt", "author", "auto",
    "autumn", "average", "avocado", "avoid", "awake", "aware", "away", "awesome", "awful", "awkward", "axis", "baby",
    "bachelor", "bacon", "badge", "bag", "balance", "balcony", "ball", "bamboo", "banana", "banner", "bar", "barely",
    "bargain", "barrel", "base", "basic", "basket", "battle", "beach", "bean", "beauty", "because", "become", "beef",
    "before", "begin", "behave", "behind", "believe", "below", "belt", "bench", "benefit", "best", "betray", "better",
    "between", "beyond", "bicycle", "bid", "bike", "bind", "biology", "bird", "birth", "bitter", "black", "blade",
    "blame", "blanket", "blast", "bleak", "bless", "blind", "blood", "blossom", "blouse", "blue", "blur", "blush",
    "board", "boat", "body", "boil", "bomb", "bone", "bonus", "book", "boost", "border", "boring", "borrow", "boss",
    "bottom", "bounce", "box", "boy", "bracket", "brain", "brand", "brass", "brave", "bread", "breeze", "brick",
    "bridge", "brief", "bright", "bring", "brisk", "broccoli", "broken", "bronze", "broom", "brother", "brown",
    "brush", "bubble", "buddy", "budget", "buffalo", "build", "bulb", "bulk", "bullet", "bundle", "bunker", "burden",
    "burger", "burst", "bus", "business", "busy", "butter", "buyer", "buzz", "cabbage", "cabin", "cable", "cactus",
    "cage", "cake", "call", "calm", "camera", "camp", "can", "canal", "cancel", "candy", "cannon", "canoe", "canvas",
    "canyon", "capable", "capital", "captain", "car", "carbon", "card", "cargo", "carpet", "carry", "cart", "case",
    "cash", "casino", "castle", "casual", "cat", "catalog", "catch", "category", "cattle", "caught", "cause",
    "caution", "cave", "ceiling", "celery", "cement", "census", "century", "cereal", "certain", "chair", "chalk",
    "champion", "change", "chaos", "chapter", "charge", "chase", "chat", "cheap", "check", "cheese", "chef", "cherry",
    "chest", "chicken", "chief", "child", "chimney", "choice", "choose", "chronic", "chuckle", "chunk", "churn",
    "cigar", "cinnamon", "circle", "citizen", "city", "civil", "claim", "clap", "clarify", "claw", "clay", "clean",
    "clerk", "clever", "click", "client", "cliff", "climb", "clinic", "clip", "clock", "clog", "close", "cloth",
    "cloud", "clown", "club", "clump", "cluster", "clutch", "coach", "coast", "coconut", "code", "coffee", "coil",
    "coin", "collect", "color", "column", "combine", "come", "comfort", "comic", "common", "company", "concert",
    "conduct", "confirm", "congress", "connect", "consider", "control", "convince", "cook", "cool", "copper", "copy",
    "coral", "core", "corn", "correct", "cost", "cotton", "couch", "country", "couple", "course", "cousin", "cover",
    "coyote", "crack", "cradle", "craft", "cram", "crane", "crash", "crater", "crawl", "crazy", "cream", "credit",
    "creek", "crew", "cricket", "crime", "crisp", "critic", "crop", "cross", "crouch", "crowd", "crucial", "cruel",
    "cruise", "crumble", "crunch", "crush", "cry", "crystal", "cube", "culture", "cup", "cupboard", "curious",
    "current", "curtain", "curve", "cushion", "custom", "cute", "cycle", "dad", "damage", "damp", "dance", "danger",
    "daring", "dash", "daughter", "dawn", "day", "deal", "debate", "debris", "decade", "december", "decide", "decline",
    "decorate", "decrease", "deer", "defense", "define", "defy", "degree", "delay", "deliver", "demand", "demise",
    "denial", "dentist", "deny", "depart", "depend", "deposit", "depth", "deputy", "derive", "describe", "desert",
    "design", "desk", "despair", "destroy", "detail", "detect", "develop", "device", "devote", "diagram", "dial",
    "diamond", "diary", "dice", "diesel", "diet", "differ", "digital", "dignity", "dilemma", "dinner", "dinosaur",
    "direct", "dirt", "disagree", "discover", "disease", "dish", "dismiss", "disorder", "display", "distance",
    "divert", "divide", "divorce", "dizzy", "doctor", "document", "dog", "doll", "dolphin", "domain", "donate",
    "donkey", "donor", "door", "dose", "double", "dove", "draft", "dragon", "drama", "drastic", "draw", "dream",
    "dress", "drift", "drill", "drink", "drip", "drive", "drop", "drum", "dry", "duck", "dumb", "dune", "during",
    "dust", "dutch", "duty", "dwarf", "dynamic", "eager", "eagle", "early", "earn", "earth", "easily", "east", "easy",
    "echo", "ecology", "economy", "edge", "edit", "educate", "effort", "egg", "eight", "either", "elbow", "elder",
    "electric", "elegant", "element", "elephant", "elevator", "elite", "else", "embark", "embody", "embrace", "emerge",
    "emotion", "employ", "empower", "empty", "enable", "enact", "end", "endless", "endorse", "enemy", "energy",
    "enforce", "engage", "engine", "enhance", "enjoy", "enlist", "enough", "enrich", "enroll", "ensure", "enter",
    "entire", "entry", "envelope", "episode", "equal", "equip", "era", "erase", "erode", "erosion", "error", "erupt",
    "escape", "essay", "essence", "estate", "eternal", "ethics", "evidence", "evil", "evoke", "evolve", "exact",
    "example", "excess", "exchange", "excite", "exclude", "excuse", "execute", "exercise", "exhaust", "exhibit",
    "exile", "exist", "exit", "exotic", "expand", "expect", "expire", "explain", "expose", "express", "extend",
    "extra", "eye", "eyebrow", "fabric", "face", "faculty", "fade", "faint", "faith", "fall", "false", "fame",
    "family", "famous", "fan", "fancy", "fantasy", "farm", "fashion", "fat", "fatal", "father", "fatigue", "fault",
    "favorite", "feature", "february", "federal", "fee", "feed", "feel", "female", "fence", "festival", "fetch",
    "fever", "few", "fiber", "fiction", "field", "figure", "file", "film", "filter", "final", "find", "fine", "finger",
    "finish", "fire", "firm", "first", "fiscal", "fish", "fit", "fitness", "fix", "flag", "flame", "flash", "flat",
    "flavor", "flee", "flight", "flip", "float", "flock", "floor", "flower", "fluid", "flush", "fly", "foam", "focus",
    "fog", "foil", "fold", "follow", "food", "foot", "force", "forest", "forget", "fork", "fortune", "forum",
    "forward", "fossil", "foster", "found", "fox", "fragile", "frame", "frequent", "fresh", "friend", "fringe", "frog",
    "front", "frost", "frown", "frozen", "fruit", "fuel", "fun", "funny", "furnace", "fury", "future", "gadget",
    "gain", "galaxy", "gallery", "game", "gap", "garage", "garbage", "garden", "garlic", "garment", "gas", "gasp",
    "gate", "gather", "gauge", "gaze", "general", "genius", "genre", "gentle", "genuine", "gesture", "ghost", "giant",
    "gift", "giggle", "ginger", "giraffe", "girl", "give", "glad", "glance", "glare", "glass", "glide", "glimpse",
    "globe", "gloom", "glory", "glove", "glow", "glue", "goat", "goddess", "gold", "good", "goose", "gorilla",
    "gospel", "gossip", "govern", "gown", "grab", "grace", "grain", "grant", "grape", "grass", "gravity", "great",
    "green", "grid", "grief", "grit", "grocery", "group", "grow", "grunt", "guard", "guess", "guide", "guilt",
    "guitar", "gun", "gym", "habit", "hair", "half", "hammer", "hamster", "hand", "happy", "harbor", "hard", "harsh",
    "harvest", "hat", "have", "hawk", "hazard", "head", "health", "heart", "heavy", "hedgehog", "height", "hello",
    "helmet", "help", "hen", "hero", "hidden", "high", "hill", "hint", "hip", "hire", "history", "hobby", "hockey",
    "hold", "hole", "holiday", "hollow", "home", "honey", "hood", "hope", "horn", "horror", "horse", "hospital",
    "host", "hotel", "hour", "hover", "hub", "huge", "human", "humble", "humor", "hundred", "hungry", "hunt", "hurdle",
    "hurry", "hurt", "husband", "hybrid", "ice", "icon", "idea", "identify", "idle", "ignore", "ill", "illegal",
    "illness", "image", "imitate", "immense", "immune", "impact", "impose", "improve", "impulse", "inch", "include",
    "income", "increase", "index", "indicate", "indoor", "industry", "infant", "inflict", "inform", "inhale",
    "inherit", "initial", "inject", "injury", "inmate", "inner", "innocent", "input", "inquiry", "insane", "insect",
    "inside", "inspire", "install", "intact", "interest", "into", "invest", "invite", "involve", "iron", "island",
    "isolate", "issue", "item", "ivory", "jacket", "jaguar", "jar", "jazz", "jealous", "jeans", "jelly", "jewel",
    "job", "join", "joke", "journey", "joy", "judge", "juice", "jump", "jungle", "junior", "junk", "just", "kangaroo",
    "keen", "keep", "ketchup", "key", "kick", "kid", "kidney", "kind", "kingdom", "kiss", "kit", "kitchen", "kite",
    "kitten", "kiwi", "knee", "knife", "knock", "know", "lab", "label", "labor", "ladder", "lady", "lake", "lamp",
    "language", "laptop", "large", "later", "latin", "laugh", "laundry", "lava", "law", "lawn", "lawsuit", "layer",
    "lazy", "leader", "leaf", "learn", "leave", "lecture", "left", "leg", "legal", "legend", "leisure", "lemon",
    "lend", "length", "lens", "leopard", "lesson", "letter", "level", "liar", "liberty", "library", "license", "life",
    "lift", "light", "like", "limb", "limit", "link", "lion", "liquid", "list", "little", "live", "lizard", "load",
    "loan", "lobster", "local", "lock", "logic", "lonely", "long", "loop", "lottery", "loud", "lounge", "love",
    "loyal", "lucky", "luggage", "lumber", "lunar", "lunch", "luxury", "lyrics", "machine", "mad", "magic", "magnet",
    "maid", "mail", "main", "major", "make", "mammal", "man", "manage", "mandate", "mango", "mansion", "manual",
    "maple", "marble", "march", "margin", "marine", "market", "marriage", "mask", "mass", "master", "match",
    "material", "math", "matrix", "matter", "maximum", "maze", "meadow", "mean", "measure", "meat", "mechanic",
    "medal", "media", "melody", "melt", "member", "memory", "mention", "menu", "mercy", "merge", "merit", "merry",
    "mesh", "message", "metal", "method", "middle", "midnight", "milk", "million", "mimic", "mind", "minimum", "minor",
    "minute", "miracle", "mirror", "misery", "miss", "mistake", "mix", "mixed", "mixture", "mobile", "model", "modify",
    "mom", "moment", "monitor", "monkey", "monster", "month", "moon", "moral", "more", "morning", "mosquito", "mother",
    "motion", "motor", "mountain", "mouse", "move", "movie", "much", "muffin", "mule", "multiply", "muscle", "museum",
    "mushroom", "music", "must", "mutual", "myself", "mystery", "myth", "naive", "name", "napkin", "narrow", "nasty",
    "nation", "nature", "near", "neck", "need", "negative", "neglect", "neither", "nephew", "nerve", "nest", "net",
    "network", "neutral", "never", "news", "next", "nice", "night", "noble", "noise", "nominee", "noodle", "normal",
    "north", "nose", "notable", "note", "nothing", "notice", "novel", "now", "nuclear", "number", "nurse", "nut",
    "oak", "obey", "object", "oblige", "obscure", "observe", "obtain", "obvious", "occur", "ocean", "october", "odor",
    "off", "offer", "office", "often", "oil", "okay", "old", "olive", "olympic", "omit", "once", "one", "onion",
    "online", "only", "open", "opera", "opinion", "oppose", "option", "orange", "orbit", "orchard", "order",
    "ordinary", "organ", "orient", "original", "orphan", "ostrich", "other", "outdoor", "outer", "output", "outside",
    "oval", "oven", "over", "own", "owner", "oxygen", "oyster", "ozone", "pact", "paddle", "page", "pair", "palace",
    "palm", "panda", "panel", "panic", "panther", "paper", "parade", "parent", "park", "parrot", "party", "pass",
    "patch", "path", "patient", "patrol", "pattern", "pause", "pave", "payment", "peace", "peanut", "pear", "peasant",
    "pelican", "pen", "penalty", "pencil", "people", "pepper", "perfect", "permit", "person", "pet", "phone", "photo",
    "phrase", "physical", "piano", "picnic", "picture", "piece", "pig", "pigeon", "pill", "pilot", "pink", "pioneer",
    "pipe", "pistol", "pitch", "pizza", "place", "planet", "plastic", "plate", "play", "please", "pledge", "pluck",
    "plug", "plunge", "poem", "poet", "point", "polar", "pole", "police", "pond", "pony", "pool", "popular", "portion",
    "position", "possible", "post", "potato", "pottery", "poverty", "powder", "power", "practice", "praise", "predict",
    "prefer", "prepare", "present", "pretty", "prevent", "price", "pride", "primary", "print", "priority", "prison",
    "private", "prize", "problem", "process", "produce", "profit", "program", "project", "promote", "proof",
    "property", "prosper", "protect", "proud", "provide", "public", "pudding", "pull", "pulp", "pulse", "pumpkin",
    "punch", "pupil", "puppy", "purchase", "purity", "purpose", "purse", "push", "put", "puzzle", "pyramid", "quality",
    "quantum", "quarter", "question", "quick", "quit", "quiz", "quote", "rabbit", "raccoon", "race", "rack", "radar",
    "radio", "rail", "rain", "raise", "rally", "ramp", "ranch", "random", "range", "rapid", "rare", "rate", "rather",
    "raven", "raw", "razor", "ready", "real", "reason", "rebel", "rebuild", "recall", "receive", "recipe", "record",
    "recycle", "reduce", "reflect", "reform", "refuse", "region", "regret", "regular", "reject", "relax", "release",
    "relief", "rely", "remain", "remember", "remind", "remove", "render", "renew", "rent", "reopen", "repair",
    "repeat", "replace", "report", "require", "rescue", "resemble", "resist", "resource", "response", "result",
    "retire", "retreat", "return", "reunion", "reveal", "review", "reward", "rhythm", "rib", "ribbon", "rice", "rich",
    "ride", "ridge", "rifle", "right", "rigid", "ring", "riot", "ripple", "risk", "ritual", "rival", "river", "road",
    "roast", "robot", "robust", "rocket", "romance", "roof", "rookie", "room", "rose", "rotate", "rough", "round",
    "route", "royal", "rubber", "rude", "rug", "rule", "run", "runway", "rural", "sad", "saddle", "sadness", "safe",
    "sail", "salad", "salmon", "salon", "salt", "salute", "same", "sample", "sand", "satisfy", "satoshi", "sauce",
    "sausage", "save", "say", "scale", "scan", "scare", "scatter", "scene", "scheme", "school", "science", "scissors",
    "scorpion", "scout", "scrap", "screen", "script", "scrub", "sea", "search", "season", "seat", "second", "secret",
    "section", "security", "seed", "seek", "segment", "select", "sell", "seminar", "senior", "sense", "sentence",
    "series", "service", "session", "settle", "setup", "seven", "shadow", "shaft", "shallow", "share", "shed", "shell",
    "sheriff", "shield", "shift", "shine", "ship", "shiver", "shock", "shoe", "shoot", "shop", "short", "shoulder",
    "shove", "shrimp", "shrug", "shuffle", "shy", "sibling", "sick", "side", "siege", "sight", "sign", "silent",
    "silk", "silly", "silver", "similar", "simple", "since", "sing", "siren", "sister", "situate", "six", "size",
    "skate", "sketch", "ski", "skill", "skin", "skirt", "skull", "slab", "slam", "sleep", "slender", "slice", "slide",
    "slight", "slim", "slogan", "slot", "slow", "slush", "small", "smart", "smile", "smoke", "smooth", "snack",
    "snake", "snap", "sniff", "snow", "soap", "soccer", "social", "sock", "soda", "soft", "solar", "soldier", "solid",
    "solution", "solve", "someone", "song", "soon", "sorry", "sort", "soul", "sound", "soup", "source", "south",
    "space", "spare", "spatial", "spawn", "speak", "special", "speed", "spell", "spend", "sphere", "spice", "spider",
    "spike", "spin", "spirit", "split", "spoil", "sponsor", "spoon", "sport", "spot", "spray", "spread", "spring",
    "spy", "square", "squeeze", "squirrel", "stable", "stadium", "staff", "stage", "stairs", "stamp", "stand", "start",
    "state", "stay", "steak", "steel", "stem", "step", "stereo", "stick", "still", "sting", "stock", "stomach",
    "stone", "stool", "story", "stove", "strategy", "street", "strike", "strong", "struggle", "student", "stuff",
    "stumble", "style", "subject", "submit", "subway", "success", "such", "sudden", "suffer", "sugar", "suggest",
    "suit", "summer", "sun", "sunny", "sunset", "super", "supply", "supreme", "sure", "surface", "surge", "surprise",
    "surround", "survey", "suspect", "sustain", "swallow", "swamp", "swap", "swarm", "swear", "sweet", "swift", "swim",
    "swing", "switch", "sword", "symbol", "symptom", "syrup", "system", "table", "tackle", "tag", "tail", "talent",
    "talk", "tank", "tape", "target", "task", "taste", "tattoo", "taxi", "teach", "team", "tell", "ten", "tenant",
    "tennis", "tent", "term", "test", "text", "thank", "that", "theme", "then", "theory", "there", "they", "thing",
    "this", "thought", "three", "thrive", "throw", "thumb", "thunder", "ticket", "tide", "tiger", "tilt", "timber",
    "time", "tiny", "tip", "tired", "tissue", "title", "toast", "tobacco", "today", "toddler", "toe", "together",
    "toilet", "token", "tomato", "tomorrow", "tone", "tongue", "tonight", "tool", "tooth", "top", "topic", "topple",
    "torch", "tornado", "tortoise", "toss", "total", "tourist", "toward", "tower", "town", "toy", "track", "trade",
    "traffic", "tragic", "train", "transfer", "trap", "trash", "travel", "tray", "treat", "tree", "trend", "trial",
    "tribe", "trick", "trigger", "trim", "trip", "trophy", "trouble", "truck", "true", "truly", "trumpet", "trust",
    "truth", "try", "tube", "tuition", "tumble", "tuna", "tunnel", "turkey", "turn", "turtle", "twelve", "twenty",
    "twice", "twin", "twist", "two", "type", "typical", "ugly", "umbrella", "unable", "unaware", "uncle", "uncover",
    "under", "undo", "unfair", "unfold", "unhappy", "uniform", "unique", "unit", "universe", "unknown", "unlock",
    "until", "unusual", "unveil", "update", "upgrade", "uphold", "upon", "upper", "upset", "urban", "urge", "usage",
    "use", "used", "useful", "useless", "usual", "utility", "vacant", "vacuum", "vague", "valid", "valley", "valve",
    "van", "vanish", "vapor", "various", "vast", "vault", "vehicle", "velvet", "vendor", "venture", "venue", "verb",
    "verify", "version", "very", "vessel", "veteran", "viable", "vibrant", "vicious", "victory", "video", "view",
    "village", "vintage", "violin", "virtual", "virus", "visa", "visit", "visual", "vital", "vivid", "vocal", "voice",
    "void", "volcano", "volume", "vote", "voyage", "wage", "wagon", "wait", "walk", "wall", "walnut", "want",
    "warfare", "warm", "warrior", "wash", "wasp", "waste", "water", "wave", "way", "wealth", "weapon", "wear",
    "weasel", "weather", "web", "wedding", "weekend", "weird", "welcome", "west", "wet", "whale", "what", "wheat",
    "wheel", "when", "where", "whip", "whisper", "wide", "width", "wife", "wild", "will", "win", "window", "wine",
    "wing", "wink", "winner", "winter", "wire", "wisdom", "wise", "wish", "witness", "wolf", "woman", "wonder", "wood",
    "wool", "word", "work", "world", "worry", "worth", "wrap", "wreck", "wrestle", "wrist", "write", "wrong", "yard",
    "year", "yellow", "you", "young", "youth", "zebra", "zero", "zone", "zoo"
};

void TGWalletCryptoClear(void *data, size_t length)
{
    if (data != NULL && length != 0)
        OPENSSL_cleanse(data, length);
}

void TGWalletCryptoFree(void *data, size_t length)
{
    if (data == NULL)
        return;
    TGWalletCryptoClear(data, length);
    free(data);
}

int TGWalletCryptoMnemonicWordIndex(const char *word)
{
    if (word == NULL)
        return -1;
    int low = 0;
    int high = TGWalletCryptoWordCount - 1;
    while (low <= high)
    {
        int middle = low + (high - low) / 2;
        int comparison = strcmp(TGWalletCryptoWords[middle], word);
        if (comparison == 0)
            return middle;
        if (comparison < 0)
            low = middle + 1;
        else
            high = middle - 1;
    }
    return -1;
}

const char *TGWalletCryptoMnemonicWord(int index)
{
    if (index < 0 || index >= TGWalletCryptoWordCount)
        return NULL;
    return TGWalletCryptoWords[index];
}

static bool TGWalletCryptoHalfEntropy(const char *const *words, uint8_t entropy[TGWalletCryptoEntropyLength])
{
    uint8_t packed[TGWalletCryptoEntropyLength + 1];
    memset(packed, 0, sizeof(packed));
    for (int index = 0; index < TGWalletCryptoMnemonicHalfWordCount; index++)
    {
        int value = TGWalletCryptoMnemonicWordIndex(words[index]);
        if (value < 0)
        {
            TGWalletCryptoClear(packed, sizeof(packed));
            return false;
        }
        for (int bit = 0; bit < 11; bit++)
        {
            if (((value >> (10 - bit)) & 1) != 0)
            {
                int position = index * 11 + bit;
                packed[position / 8] |= (uint8_t)(1 << (7 - position % 8));
            }
        }
    }
    uint8_t digest[SHA256_DIGEST_LENGTH];
    SHA256(packed, TGWalletCryptoEntropyLength, digest);
    bool valid = (packed[TGWalletCryptoEntropyLength] & 0xf0) == (digest[0] & 0xf0);
    if (valid && entropy != NULL)
        memcpy(entropy, packed, TGWalletCryptoEntropyLength);
    TGWalletCryptoClear(packed, sizeof(packed));
    TGWalletCryptoClear(digest, sizeof(digest));
    return valid;
}

bool TGWalletCryptoMnemonicIsValid(const char *const *words, size_t count)
{
    if (words == NULL || (count != TGWalletCryptoMnemonicHalfWordCount && count != TGWalletCryptoMnemonicMaxWordCount))
        return false;
    for (size_t offset = 0; offset < count; offset += TGWalletCryptoMnemonicHalfWordCount)
    {
        if (!TGWalletCryptoHalfEntropy(words + offset, NULL))
            return false;
    }
    return true;
}

static bool TGWalletCryptoHmacSha512(const uint8_t *key, size_t keyLength, const uint8_t *first, size_t firstLength, const uint8_t *second, size_t secondLength, uint8_t output[64])
{
    unsigned int outputLength = 0;
    if (second == NULL || secondLength == 0)
        return HMAC(EVP_sha512(), key, (int)keyLength, first, firstLength, output, &outputLength) != NULL && outputLength == 64;
    size_t length = firstLength + secondLength;
    uint8_t *buffer = (uint8_t *)malloc(length);
    if (buffer == NULL)
        return false;
    memcpy(buffer, first, firstLength);
    memcpy(buffer + firstLength, second, secondLength);
    bool result = HMAC(EVP_sha512(), key, (int)keyLength, buffer, length, output, &outputLength) != NULL && outputLength == 64;
    TGWalletCryptoFree(buffer, length);
    return result;
}

static bool TGWalletCryptoHmacSha256(const uint8_t *key, size_t keyLength, const uint8_t *data, size_t length, uint8_t output[32])
{
    unsigned int outputLength = 0;
    return HMAC(EVP_sha256(), key, (int)keyLength, data, length, output, &outputLength) != NULL && outputLength == 32;
}

static bool TGWalletCryptoEd25519PublicKey(const uint8_t privateKey[TGWalletCryptoKeyLength], uint8_t publicKey[TGWalletCryptoKeyLength])
{
    EVP_PKEY *key = EVP_PKEY_new_raw_private_key(EVP_PKEY_ED25519, NULL, privateKey, TGWalletCryptoKeyLength);
    if (key == NULL)
        return false;
    size_t length = TGWalletCryptoKeyLength;
    bool result = EVP_PKEY_get_raw_public_key(key, publicKey, &length) == 1 && length == TGWalletCryptoKeyLength;
    EVP_PKEY_free(key);
    return result;
}

static bool TGWalletCryptoHalfPrivateKey(const char *const *words, uint8_t privateKey[TGWalletCryptoKeyLength])
{
    if (!TGWalletCryptoHalfEntropy(words, NULL))
        return false;
    size_t phraseLength = 0;
    for (int index = 0; index < TGWalletCryptoMnemonicHalfWordCount; index++)
        phraseLength += strlen(words[index]) + (index == 0 ? 0 : 1);
    char *phrase = (char *)malloc(phraseLength + 1);
    if (phrase == NULL)
        return false;
    size_t offset = 0;
    for (int index = 0; index < TGWalletCryptoMnemonicHalfWordCount; index++)
    {
        if (index != 0)
            phrase[offset++] = ' ';
        size_t wordLength = strlen(words[index]);
        memcpy(phrase + offset, words[index], wordLength);
        offset += wordLength;
    }
    phrase[offset] = 0;

    uint8_t seed[TGWalletCryptoSeedLength];
    static const char salt[] = "mnemonic";
    bool result = PKCS5_PBKDF2_HMAC(phrase, (int)phraseLength, (const unsigned char *)salt, (int)(sizeof(salt) - 1), TGWalletCryptoSeedRounds, EVP_sha512(), TGWalletCryptoSeedLength, seed) == 1;
    TGWalletCryptoFree(phrase, phraseLength + 1);

    uint8_t node[64];
    static const char masterKey[] = "ed25519 seed";
    if (result)
        result = TGWalletCryptoHmacSha512((const uint8_t *)masterKey, sizeof(masterKey) - 1, seed, sizeof(seed), NULL, 0, node);
    for (size_t level = 0; result && level < sizeof(TGWalletCryptoAccountPath) / sizeof(TGWalletCryptoAccountPath[0]); level++)
    {
        uint32_t index = TGWalletCryptoAccountPath[level] | 0x80000000u;
        uint8_t data[1 + TGWalletCryptoKeyLength + 4];
        data[0] = 0;
        memcpy(data + 1, node, TGWalletCryptoKeyLength);
        data[33] = (uint8_t)(index >> 24);
        data[34] = (uint8_t)(index >> 16);
        data[35] = (uint8_t)(index >> 8);
        data[36] = (uint8_t)index;
        uint8_t child[64];
        result = TGWalletCryptoHmacSha512(node + TGWalletCryptoKeyLength, TGWalletCryptoKeyLength, data, sizeof(data), NULL, 0, child);
        memcpy(node, child, sizeof(node));
        TGWalletCryptoClear(child, sizeof(child));
        TGWalletCryptoClear(data, sizeof(data));
    }
    if (result)
        memcpy(privateKey, node, TGWalletCryptoKeyLength);
    TGWalletCryptoClear(node, sizeof(node));
    TGWalletCryptoClear(seed, sizeof(seed));
    return result;
}

bool TGWalletCryptoMnemonicHalfPublicKey(const char *const *words, uint8_t publicKey[TGWalletCryptoKeyLength])
{
    uint8_t privateKey[TGWalletCryptoKeyLength];
    bool result = TGWalletCryptoHalfPrivateKey(words, privateKey) && TGWalletCryptoEd25519PublicKey(privateKey, publicKey);
    TGWalletCryptoClear(privateKey, sizeof(privateKey));
    return result;
}

bool TGWalletCryptoMnemonicSigningPublicKey(const char *const *words, size_t count, uint8_t publicKey[TGWalletCryptoKeyLength])
{
    if (!TGWalletCryptoMnemonicIsValid(words, count))
        return false;
    return TGWalletCryptoMnemonicHalfPublicKey(words + (count - TGWalletCryptoMnemonicHalfWordCount), publicKey);
}

bool TGWalletCryptoMnemonicAnchorPublicKey(const char *const *words, size_t count, uint8_t publicKey[TGWalletCryptoKeyLength])
{
    if (!TGWalletCryptoMnemonicIsValid(words, count))
        return false;
    return TGWalletCryptoMnemonicHalfPublicKey(words, publicKey);
}

bool TGWalletCryptoWalletAddress(const uint8_t anchorPublicKey[TGWalletCryptoKeyLength], int32_t *workchain, uint8_t hash[TGWalletCryptoKeyLength])
{
    if (anchorPublicKey == NULL || workchain == NULL || hash == NULL)
        return false;
    uint8_t code[2 + TGWalletCryptoWalletCodeLength];
    code[0] = 0;
    code[1] = TGWalletCryptoWalletCodeLength * 2;
    memcpy(code + 2, TGWalletCryptoWalletCode, TGWalletCryptoWalletCodeLength);

    uint8_t data[2 + 1 + 4 + 4 + TGWalletCryptoKeyLength];
    memset(data, 0, sizeof(data));
    data[1] = (sizeof(data) - 2) * 2;
    data[7] = (uint8_t)(TGWalletCryptoWalletId >> 24);
    data[8] = (uint8_t)(TGWalletCryptoWalletId >> 16);
    data[9] = (uint8_t)(TGWalletCryptoWalletId >> 8);
    data[10] = (uint8_t)TGWalletCryptoWalletId;
    memcpy(data + 11, anchorPublicKey, TGWalletCryptoKeyLength);

    uint8_t stateInit[3 + 2 + 2 + SHA256_DIGEST_LENGTH * 2];
    memset(stateInit, 0, sizeof(stateInit));
    stateInit[0] = 2;
    stateInit[1] = 1;
    stateInit[2] = 0x34;
    SHA256(code, sizeof(code), stateInit + 7);
    SHA256(data, sizeof(data), stateInit + 7 + SHA256_DIGEST_LENGTH);
    SHA256(stateInit, sizeof(stateInit), hash);
    *workchain = 0;
    return true;
}

static bool TGWalletCryptoEd25519Sign(const uint8_t privateKey[TGWalletCryptoKeyLength], const uint8_t *message, size_t length, uint8_t signature[TGWalletCryptoSignatureLength])
{
    EVP_PKEY *key = EVP_PKEY_new_raw_private_key(EVP_PKEY_ED25519, NULL, privateKey, TGWalletCryptoKeyLength);
    if (key == NULL)
        return false;
    EVP_MD_CTX *context = EVP_MD_CTX_new();
    size_t signatureLength = TGWalletCryptoSignatureLength;
    bool result = context != NULL && EVP_DigestSignInit(context, NULL, NULL, NULL, key) == 1 && EVP_DigestSign(context, signature, &signatureLength, message, length) == 1 && signatureLength == TGWalletCryptoSignatureLength;
    EVP_MD_CTX_free(context);
    EVP_PKEY_free(key);
    if (!result)
        TGWalletCryptoClear(signature, TGWalletCryptoSignatureLength);
    return result;
}

bool TGWalletCryptoMnemonicSignTonProof(const char *const *words, size_t count, int32_t workchain, const uint8_t addressHash[TGWalletCryptoKeyLength], const char *domain, size_t domainLength, uint64_t timestamp, const uint8_t *payload, size_t payloadLength, uint8_t signature[TGWalletCryptoSignatureLength])
{
    if (words == NULL || addressHash == NULL || domain == NULL || domainLength == 0 || (uint64_t)domainLength > UINT32_MAX || (payload == NULL && payloadLength != 0) || signature == NULL)
        return false;
    if (!TGWalletCryptoMnemonicIsValid(words, count))
        return false;

    uint8_t wrapped[2 + sizeof(TGWalletCryptoTonConnectPrefix) - 1 + SHA256_DIGEST_LENGTH];
    uint8_t header[4 + TGWalletCryptoKeyLength + 4];
    uint8_t timestampBytes[8];
    header[0] = (uint8_t)((uint32_t)workchain >> 24);
    header[1] = (uint8_t)((uint32_t)workchain >> 16);
    header[2] = (uint8_t)((uint32_t)workchain >> 8);
    header[3] = (uint8_t)(uint32_t)workchain;
    memcpy(header + 4, addressHash, TGWalletCryptoKeyLength);
    for (int index = 0; index < 4; index++)
        header[4 + TGWalletCryptoKeyLength + index] = (uint8_t)((uint32_t)domainLength >> (8 * index));
    for (int index = 0; index < 8; index++)
        timestampBytes[index] = (uint8_t)(timestamp >> (8 * index));
    wrapped[0] = 0xff;
    wrapped[1] = 0xff;
    memcpy(wrapped + 2, TGWalletCryptoTonConnectPrefix, sizeof(TGWalletCryptoTonConnectPrefix) - 1);
    EVP_MD_CTX *context = EVP_MD_CTX_new();
    unsigned int messageHashLength = 0;
    bool hashed = context != NULL && EVP_DigestInit_ex(context, EVP_sha256(), NULL) == 1 && EVP_DigestUpdate(context, TGWalletCryptoTonProofPrefix, sizeof(TGWalletCryptoTonProofPrefix) - 1) == 1 && EVP_DigestUpdate(context, header, sizeof(header)) == 1 && EVP_DigestUpdate(context, domain, domainLength) == 1 && EVP_DigestUpdate(context, timestampBytes, sizeof(timestampBytes)) == 1 && (payloadLength == 0 || EVP_DigestUpdate(context, payload, payloadLength) == 1) && EVP_DigestFinal_ex(context, wrapped + 2 + sizeof(TGWalletCryptoTonConnectPrefix) - 1, &messageHashLength) == 1 && messageHashLength == SHA256_DIGEST_LENGTH;
    EVP_MD_CTX_free(context);
    if (!hashed)
        return false;
    uint8_t digest[SHA256_DIGEST_LENGTH];
    SHA256(wrapped, sizeof(wrapped), digest);

    uint8_t privateKey[TGWalletCryptoKeyLength];
    bool result = TGWalletCryptoHalfPrivateKey(words + (count - TGWalletCryptoMnemonicHalfWordCount), privateKey) && TGWalletCryptoEd25519Sign(privateKey, digest, sizeof(digest), signature);
    TGWalletCryptoClear(privateKey, sizeof(privateKey));
    TGWalletCryptoClear(digest, sizeof(digest));
    return result;
}

bool TGWalletCryptoGenerateKeyPair(TGWalletCryptoKeyPair *keyPair)
{
    if (keyPair == NULL)
        return false;
    if (RAND_bytes(keyPair->privateKey, TGWalletCryptoKeyLength) != 1 || !TGWalletCryptoEd25519PublicKey(keyPair->privateKey, keyPair->publicKey))
    {
        TGWalletCryptoClear(keyPair, sizeof(*keyPair));
        return false;
    }
    return true;
}

static void TGWalletCryptoReverse(uint8_t *data, size_t length)
{
    for (size_t index = 0; index < length / 2; index++)
    {
        uint8_t value = data[index];
        data[index] = data[length - 1 - index];
        data[length - 1 - index] = value;
    }
}

static bool TGWalletCryptoMontgomeryPublicKey(const uint8_t edwardsPublicKey[TGWalletCryptoKeyLength], uint8_t montgomeryPublicKey[TGWalletCryptoKeyLength])
{
    static const uint8_t prime[TGWalletCryptoKeyLength] = {
        0x7f, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff,
        0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xed
    };
    uint8_t buffer[TGWalletCryptoKeyLength];
    memcpy(buffer, edwardsPublicKey, TGWalletCryptoKeyLength);
    buffer[TGWalletCryptoKeyLength - 1] &= 0x7f;
    TGWalletCryptoReverse(buffer, TGWalletCryptoKeyLength);

    BN_CTX *context = BN_CTX_new();
    BIGNUM *p = BN_bin2bn(prime, TGWalletCryptoKeyLength, NULL);
    BIGNUM *y = BN_bin2bn(buffer, TGWalletCryptoKeyLength, NULL);
    BIGNUM *numerator = BN_new();
    BIGNUM *denominator = BN_new();
    BIGNUM *inverse = BN_new();
    BIGNUM *u = BN_new();
    bool result = context != NULL && p != NULL && y != NULL && numerator != NULL && denominator != NULL && inverse != NULL && u != NULL;
    if (result)
        result = BN_add(numerator, y, BN_value_one()) == 1 && BN_sub(denominator, BN_value_one(), y) == 1;
    if (result)
        result = BN_nnmod(numerator, numerator, p, context) == 1 && BN_nnmod(denominator, denominator, p, context) == 1;
    if (result)
        result = BN_mod_inverse(inverse, denominator, p, context) != NULL;
    if (result)
        result = BN_mod_mul(u, numerator, inverse, p, context) == 1;
    if (result)
        result = BN_bn2binpad(u, montgomeryPublicKey, TGWalletCryptoKeyLength) == TGWalletCryptoKeyLength;
    if (result)
        TGWalletCryptoReverse(montgomeryPublicKey, TGWalletCryptoKeyLength);
    BN_free(u);
    BN_free(inverse);
    BN_free(denominator);
    BN_free(numerator);
    BN_free(y);
    BN_free(p);
    BN_CTX_free(context);
    TGWalletCryptoClear(buffer, sizeof(buffer));
    return result;
}

bool TGWalletCryptoSharedSecret(const uint8_t privateKey[TGWalletCryptoKeyLength], const uint8_t peerPublicKey[TGWalletCryptoKeyLength], uint8_t secret[TGWalletCryptoKeyLength])
{
    uint8_t montgomeryPublicKey[TGWalletCryptoKeyLength];
    if (!TGWalletCryptoMontgomeryPublicKey(peerPublicKey, montgomeryPublicKey))
        return false;
    uint8_t hash[SHA512_DIGEST_LENGTH];
    SHA512(privateKey, TGWalletCryptoKeyLength, hash);
    hash[0] &= 248;
    hash[31] &= 127;
    hash[31] |= 64;

    EVP_PKEY *localKey = EVP_PKEY_new_raw_private_key(EVP_PKEY_X25519, NULL, hash, TGWalletCryptoKeyLength);
    EVP_PKEY *remoteKey = EVP_PKEY_new_raw_public_key(EVP_PKEY_X25519, NULL, montgomeryPublicKey, TGWalletCryptoKeyLength);
    EVP_PKEY_CTX *context = localKey != NULL ? EVP_PKEY_CTX_new(localKey, NULL) : NULL;
    uint8_t sharedKey[TGWalletCryptoKeyLength];
    size_t sharedKeyLength = sizeof(sharedKey);
    bool result = localKey != NULL && remoteKey != NULL && context != NULL;
    if (result)
        result = EVP_PKEY_derive_init(context) == 1 && EVP_PKEY_derive_set_peer(context, remoteKey) == 1 && EVP_PKEY_derive(context, sharedKey, &sharedKeyLength) == 1 && sharedKeyLength == TGWalletCryptoKeyLength;
    uint8_t expanded[64];
    static const char label[] = "tde2e_shared_secret";
    if (result)
        result = TGWalletCryptoHmacSha512((const uint8_t *)label, sizeof(label) - 1, sharedKey, sizeof(sharedKey), NULL, 0, expanded);
    if (result)
        memcpy(secret, expanded, TGWalletCryptoKeyLength);
    EVP_PKEY_CTX_free(context);
    EVP_PKEY_free(remoteKey);
    EVP_PKEY_free(localKey);
    TGWalletCryptoClear(expanded, sizeof(expanded));
    TGWalletCryptoClear(sharedKey, sizeof(sharedKey));
    TGWalletCryptoClear(hash, sizeof(hash));
    TGWalletCryptoClear(montgomeryPublicKey, sizeof(montgomeryPublicKey));
    return result;
}

static bool TGWalletCryptoAesCbc(bool encrypt, const uint8_t key[32], const uint8_t iv[16], const uint8_t *input, size_t length, uint8_t *output)
{
    EVP_CIPHER_CTX *context = EVP_CIPHER_CTX_new();
    if (context == NULL)
        return false;
    int outputLength = 0;
    int finalLength = 0;
    bool result = EVP_CipherInit_ex(context, EVP_aes_256_cbc(), NULL, key, iv, encrypt ? 1 : 0) == 1 && EVP_CIPHER_CTX_set_padding(context, 0) == 1;
    if (result)
        result = EVP_CipherUpdate(context, output, &outputLength, input, (int)length) == 1;
    if (result)
        result = EVP_CipherFinal_ex(context, output + outputLength, &finalLength) == 1 && (size_t)(outputLength + finalLength) == length;
    EVP_CIPHER_CTX_free(context);
    return result;
}

static bool TGWalletCryptoMessageKeys(const uint8_t secret[TGWalletCryptoKeyLength], uint8_t expanded[64])
{
    static const char label[] = "tde2e_encrypt_data";
    return TGWalletCryptoHmacSha512(secret, TGWalletCryptoKeyLength, (const uint8_t *)label, sizeof(label) - 1, NULL, 0, expanded);
}

static bool TGWalletCryptoMessageCipherKeys(const uint8_t expanded[64], const uint8_t messageId[TGWalletCryptoMessageIdLength], uint8_t cipherKeys[64])
{
    return TGWalletCryptoHmacSha512(expanded, 32, messageId, TGWalletCryptoMessageIdLength, NULL, 0, cipherKeys);
}

static bool TGWalletCryptoMessageId(const uint8_t expanded[64], const uint8_t *plaintext, size_t length, uint8_t messageId[32])
{
    uint8_t *buffer = (uint8_t *)malloc(length + 4);
    if (buffer == NULL)
        return false;
    memcpy(buffer, plaintext, length);
    memset(buffer + length, 0, 4);
    bool result = TGWalletCryptoHmacSha256(expanded + 32, 32, buffer, length + 4, messageId);
    TGWalletCryptoFree(buffer, length + 4);
    return result;
}

uint8_t *TGWalletCryptoEncryptMessage(const uint8_t *message, size_t length, const uint8_t secret[TGWalletCryptoKeyLength], size_t *outputLength)
{
    if (message == NULL && length != 0)
        return NULL;
    size_t paddedLength = (TGWalletCryptoMinPadding + 15 + length) & ~(size_t)15;
    size_t prefixLength = paddedLength - length;
    uint8_t *plaintext = (uint8_t *)malloc(paddedLength);
    uint8_t *output = (uint8_t *)malloc(TGWalletCryptoMessageIdLength + paddedLength);
    uint8_t expanded[64];
    uint8_t largeMessageId[32];
    uint8_t cipherKeys[64];
    bool result = plaintext != NULL && output != NULL && RAND_bytes(plaintext, (int)prefixLength) == 1;
    if (result)
    {
        plaintext[0] = (uint8_t)prefixLength;
        if (length != 0)
            memcpy(plaintext + prefixLength, message, length);
        result = TGWalletCryptoMessageKeys(secret, expanded) && TGWalletCryptoMessageId(expanded, plaintext, paddedLength, largeMessageId);
    }
    if (result)
    {
        memcpy(output, largeMessageId, TGWalletCryptoMessageIdLength);
        result = TGWalletCryptoMessageCipherKeys(expanded, output, cipherKeys) && TGWalletCryptoAesCbc(true, cipherKeys, cipherKeys + 32, plaintext, paddedLength, output + TGWalletCryptoMessageIdLength);
    }
    TGWalletCryptoFree(plaintext, paddedLength);
    TGWalletCryptoClear(expanded, sizeof(expanded));
    TGWalletCryptoClear(largeMessageId, sizeof(largeMessageId));
    TGWalletCryptoClear(cipherKeys, sizeof(cipherKeys));
    if (!result)
    {
        TGWalletCryptoFree(output, output != NULL ? TGWalletCryptoMessageIdLength + paddedLength : 0);
        return NULL;
    }
    if (outputLength != NULL)
        *outputLength = TGWalletCryptoMessageIdLength + paddedLength;
    return output;
}

uint8_t *TGWalletCryptoDecryptMessage(const uint8_t *data, size_t length, const uint8_t secret[TGWalletCryptoKeyLength], size_t *outputLength)
{
    if (data == NULL || length < TGWalletCryptoMessageIdLength || length % 16 != 0)
        return NULL;
    size_t paddedLength = length - TGWalletCryptoMessageIdLength;
    uint8_t *plaintext = (uint8_t *)malloc(paddedLength == 0 ? 1 : paddedLength);
    uint8_t expanded[64];
    uint8_t cipherKeys[64];
    uint8_t largeMessageId[32];
    bool result = plaintext != NULL && TGWalletCryptoMessageKeys(secret, expanded) && TGWalletCryptoMessageCipherKeys(expanded, data, cipherKeys);
    if (result)
        result = TGWalletCryptoAesCbc(false, cipherKeys, cipherKeys + 32, data + TGWalletCryptoMessageIdLength, paddedLength, plaintext);
    if (result)
        result = TGWalletCryptoMessageId(expanded, plaintext, paddedLength, largeMessageId);
    if (result)
        result = CRYPTO_memcmp(largeMessageId, data, TGWalletCryptoMessageIdLength) == 0;
    size_t prefixLength = result ? plaintext[0] : 0;
    if (result)
        result = prefixLength >= TGWalletCryptoMinPadding && prefixLength <= paddedLength;
    uint8_t *output = NULL;
    size_t messageLength = paddedLength - prefixLength;
    if (result)
    {
        output = (uint8_t *)malloc(messageLength == 0 ? 1 : messageLength);
        result = output != NULL;
        if (result && messageLength != 0)
            memcpy(output, plaintext + prefixLength, messageLength);
    }
    TGWalletCryptoFree(plaintext, paddedLength);
    TGWalletCryptoClear(expanded, sizeof(expanded));
    TGWalletCryptoClear(cipherKeys, sizeof(cipherKeys));
    TGWalletCryptoClear(largeMessageId, sizeof(largeMessageId));
    if (!result)
    {
        TGWalletCryptoFree(output, output != NULL ? messageLength : 0);
        return NULL;
    }
    if (outputLength != NULL)
        *outputLength = messageLength;
    return output;
}

static uint32_t TGWalletCryptoReadUInt32(const uint8_t *bytes)
{
    return (uint32_t)bytes[0] | ((uint32_t)bytes[1] << 8) | ((uint32_t)bytes[2] << 16) | ((uint32_t)bytes[3] << 24);
}

typedef struct {
    const uint8_t *blob;
    size_t blobLength;
    bool wrapped;
    uint32_t index;
    uint32_t count;
    uint32_t setId;
} TGWalletCryptoEnvelope;

static bool TGWalletCryptoParseEnvelope(const uint8_t *data, size_t length, TGWalletCryptoEnvelope *envelope)
{
    memset(envelope, 0, sizeof(*envelope));
    if (data == NULL)
        return false;
    if (length >= 4 && TGWalletCryptoReadUInt32(data) == TGWalletCryptoEnvelopeWrapperSignature)
    {
        if (length <= TGWalletCryptoEnvelopeWrapperHeaderLength)
            return false;
        envelope->wrapped = true;
        envelope->index = TGWalletCryptoReadUInt32(data + 4);
        envelope->count = TGWalletCryptoReadUInt32(data + 8);
        envelope->setId = TGWalletCryptoReadUInt32(data + 12);
        size_t offset = TGWalletCryptoEnvelopeWrapperHeaderLength;
        size_t headerLength = 0;
        size_t dataLength = 0;
        uint8_t marker = data[offset];
        if (marker < 254)
        {
            headerLength = 1;
            dataLength = marker;
        }
        else if (marker == 254)
        {
            if (length - offset < 4)
                return false;
            headerLength = 4;
            dataLength = (size_t)data[offset + 1] | ((size_t)data[offset + 2] << 8) | ((size_t)data[offset + 3] << 16);
            if (dataLength < 254)
                return false;
        }
        else
            return false;
        size_t dataOffset = offset + headerLength;
        if (dataLength > length - dataOffset)
            return false;
        size_t dataEnd = dataOffset + dataLength;
        size_t paddingLength = (4 - ((headerLength + dataLength) % 4)) % 4;
        if (paddingLength > length - dataEnd || dataEnd + paddingLength != length)
            return false;
        for (size_t index = dataEnd; index < length; index++)
        {
            if (data[index] != 0)
                return false;
        }
        envelope->blob = data + dataOffset;
        envelope->blobLength = dataLength;
    }
    else
    {
        envelope->blob = data;
        envelope->blobLength = length;
    }
    if (envelope->blobLength <= TGWalletCryptoKeyLength)
        return false;
    size_t ciphertextLength = envelope->blobLength - TGWalletCryptoKeyLength;
    return ciphertextLength != 0 && ciphertextLength % 16 == 0;
}

bool TGWalletCryptoCombineBackupShares(const TGWalletCryptoKeyPair *keyPair, const uint8_t *const envelopes[TGWalletCryptoBackupShareCount], const size_t lengths[TGWalletCryptoBackupShareCount], uint8_t text[TGWalletCryptoBackupTextLength])
{
    if (keyPair == NULL || envelopes == NULL || lengths == NULL || text == NULL)
        return false;
    TGWalletCryptoEnvelope parsed[TGWalletCryptoBackupShareCount];
    size_t order[TGWalletCryptoBackupShareCount] = {0, 1, 2};
    bool hasWrapped = false;
    bool hasBare = false;
    for (size_t index = 0; index < TGWalletCryptoBackupShareCount; index++)
    {
        if (!TGWalletCryptoParseEnvelope(envelopes[index], lengths[index], &parsed[index]))
            return false;
        if (parsed[index].wrapped)
            hasWrapped = true;
        else
            hasBare = true;
    }
    if (hasWrapped && hasBare)
        return false;
    if (hasWrapped)
    {
        bool seen[TGWalletCryptoBackupShareCount] = {false, false, false};
        for (size_t index = 0; index < TGWalletCryptoBackupShareCount; index++)
        {
            const TGWalletCryptoEnvelope *envelope = &parsed[index];
            if (envelope->count != TGWalletCryptoBackupShareCount || envelope->index >= TGWalletCryptoBackupShareCount || envelope->setId != parsed[0].setId || seen[envelope->index])
                return false;
            seen[envelope->index] = true;
            order[envelope->index] = index;
        }
    }

    uint8_t combined[TGWalletCryptoBackupPayloadLength];
    memset(combined, 0, sizeof(combined));
    bool result = true;
    for (size_t index = 0; result && index < TGWalletCryptoBackupShareCount; index++)
    {
        const TGWalletCryptoEnvelope *envelope = &parsed[order[index]];
        uint8_t secret[TGWalletCryptoKeyLength];
        result = TGWalletCryptoSharedSecret(keyPair->privateKey, envelope->blob, secret);
        size_t payloadLength = 0;
        uint8_t *payload = result ? TGWalletCryptoDecryptMessage(envelope->blob + TGWalletCryptoKeyLength, envelope->blobLength - TGWalletCryptoKeyLength, secret, &payloadLength) : NULL;
        TGWalletCryptoClear(secret, sizeof(secret));
        result = payload != NULL && payloadLength == TGWalletCryptoBackupPayloadLength;
        if (result)
        {
            for (size_t offset = 0; offset < TGWalletCryptoBackupPayloadLength; offset++)
                combined[offset] ^= payload[offset];
        }
        TGWalletCryptoFree(payload, payloadLength);
    }
    if (result)
        result = CRYPTO_memcmp(combined, TGWalletCryptoBackupPrefix, TGWalletCryptoBackupPrefixLength) == 0;
    if (result)
        memcpy(text, combined + TGWalletCryptoBackupPrefixLength, TGWalletCryptoBackupTextLength);
    TGWalletCryptoClear(combined, sizeof(combined));
    return result;
}

bool TGWalletCryptoSplitBackupText(const uint8_t text[TGWalletCryptoBackupTextLength], const uint8_t holderPublicKeys[TGWalletCryptoBackupShareCount][TGWalletCryptoKeyLength], uint8_t *envelopes[TGWalletCryptoBackupShareCount], size_t lengths[TGWalletCryptoBackupShareCount])
{
    if (text == NULL || holderPublicKeys == NULL || envelopes == NULL || lengths == NULL)
        return false;
    for (size_t index = 0; index < TGWalletCryptoBackupShareCount; index++)
    {
        envelopes[index] = NULL;
        lengths[index] = 0;
    }
    uint8_t shares[TGWalletCryptoBackupShareCount][TGWalletCryptoBackupPayloadLength];
    bool result = RAND_bytes(shares[0] + TGWalletCryptoBackupPrefixLength, TGWalletCryptoBackupTextLength) == 1 && RAND_bytes(shares[1] + TGWalletCryptoBackupPrefixLength, TGWalletCryptoBackupTextLength) == 1;
    for (size_t index = 0; result && index < TGWalletCryptoBackupShareCount; index++)
        memcpy(shares[index], TGWalletCryptoBackupPrefix, TGWalletCryptoBackupPrefixLength);
    for (size_t offset = 0; result && offset < TGWalletCryptoBackupTextLength; offset++)
        shares[2][TGWalletCryptoBackupPrefixLength + offset] = text[offset] ^ shares[0][TGWalletCryptoBackupPrefixLength + offset] ^ shares[1][TGWalletCryptoBackupPrefixLength + offset];
    for (size_t index = 0; result && index < TGWalletCryptoBackupShareCount; index++)
    {
        TGWalletCryptoKeyPair ephemeral;
        uint8_t secret[TGWalletCryptoKeyLength];
        result = TGWalletCryptoGenerateKeyPair(&ephemeral) && TGWalletCryptoSharedSecret(ephemeral.privateKey, holderPublicKeys[index], secret);
        size_t ciphertextLength = 0;
        uint8_t *ciphertext = result ? TGWalletCryptoEncryptMessage(shares[index], TGWalletCryptoBackupPayloadLength, secret, &ciphertextLength) : NULL;
        result = ciphertext != NULL;
        if (result)
        {
            envelopes[index] = (uint8_t *)malloc(TGWalletCryptoKeyLength + ciphertextLength);
            result = envelopes[index] != NULL;
        }
        if (result)
        {
            memcpy(envelopes[index], ephemeral.publicKey, TGWalletCryptoKeyLength);
            memcpy(envelopes[index] + TGWalletCryptoKeyLength, ciphertext, ciphertextLength);
            lengths[index] = TGWalletCryptoKeyLength + ciphertextLength;
        }
        TGWalletCryptoFree(ciphertext, ciphertextLength);
        TGWalletCryptoClear(secret, sizeof(secret));
        TGWalletCryptoClear(&ephemeral, sizeof(ephemeral));
    }
    TGWalletCryptoClear(shares, sizeof(shares));
    if (!result)
    {
        for (size_t index = 0; index < TGWalletCryptoBackupShareCount; index++)
        {
            free(envelopes[index]);
            envelopes[index] = NULL;
            lengths[index] = 0;
        }
    }
    return result;
}
