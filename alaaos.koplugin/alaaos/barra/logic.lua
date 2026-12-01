-- برا السالفة ("outside the story"): everyone except one player knows the secret word. Rules, with no KOReader code.
--   * the Kindle picks a word and a random player to be "outside" (barra); everyone sees the category, only the others see the word
--   * the players talk (each describes the word without saying it), then everyone votes secretly for who is outside
--   * the outsider is caught when he alone has the most votes; a caught outsider can still win by guessing the word
--   * points: the outsider wins = he gets 2; otherwise every other player gets 1
local Logic = {}

Logic.MIN_PLAYERS, Logic.MAX_PLAYERS = 3, 10

Logic.CATEGORIES = {
    { name = "أكلات", words = { "كبسة", "مندي", "مطبق", "شاورما", "كنافة", "فلافل", "برجر", "بيتزا", "مكرونة", "سمبوسة", "حمص", "فتة" } },
    { name = "أماكن", words = { "مطار", "مستشفى", "مدرسة", "مطعم", "سوق", "حديقة", "شاطئ", "مسجد", "مكتبة", "ملعب", "فندق", "سينما" } },
    { name = "حيوانات", words = { "جمل", "أسد", "فيل", "قطة", "دب", "صقر", "حصان", "ثعلب", "دلفين", "نمر", "حمار", "بطريق" } },
    { name = "مهن", words = { "طبيب", "معلم", "طيار", "شرطي", "مهندس", "طباخ", "حلاق", "نجار", "صحفي", "محامي", "سائق", "مزارع" } },
    { name = "أشياء", words = { "مفتاح", "مظلة", "ساعة", "نظارة", "كرسي", "مرآة", "شنطة", "مكيف", "ثلاجة", "جوال", "سيارة", "سرير" } },
    { name = "مدن", words = { "مكة", "دبي", "القاهرة", "الرياض", "باريس", "لندن", "طوكيو", "اسطنبول", "الكويت", "عمّان", "مسقط", "الدوحة" } },
    { name = "رياضة", words = { "كرة القدم", "سباحة", "تنس", "كرة السلة", "جري", "ملاكمة", "غوص", "فروسية", "رماية", "شطرنج", "بلياردو", "تزلج" } },
    { name = "شخصيات", words = { "سوبرمان", "بابا نويل", "سندريلا", "علاء الدين", "سندباد", "علي بابا", "الأميرة النائمة", "رجل العنكبوت", "الجني", "القرصان", "الساحر", "الفارس" } },
}

--- A new round. category_index: 1..#CATEGORIES, or nil for a random one. rng is math.random by default.
--- Returns { n =, category =, word =, outsider = <player number> }.
function Logic.deal(n, category_index, rng)
    assert(n >= Logic.MIN_PLAYERS and n <= Logic.MAX_PLAYERS, "players")
    rng = rng or math.random
    local cat = Logic.CATEGORIES[category_index or rng(#Logic.CATEGORIES)]
    return { n = n, category = cat.name, word = cat.words[rng(#cat.words)], outsider = rng(n) }
end

--- What a player sees: { outside = true, category = } for the outsider, { word =, category = } for the others.
function Logic.card(round, player)
    if player == round.outsider then return { outside = true, category = round.category } end
    return { word = round.word, category = round.category }
end

--- Count the votes. votes[p] = the player p voted for (not p). Returns counts[1..n] and the list of players with the most votes.
function Logic.tally(votes, n)
    local counts = {}
    for p = 1, n do counts[p] = 0 end
    for voter = 1, n do
        local v = votes[voter]
        if v and v >= 1 and v <= n and v ~= voter then counts[v] = counts[v] + 1 end
    end
    local best, top = 0, {}
    for p = 1, n do
        if counts[p] > best then best, top = counts[p], { p } elseif counts[p] == best and best > 0 then top[#top + 1] = p end
    end
    return counts, top
end

--- Was the outsider caught? He is when he alone has the most votes.
function Logic.caught(votes, round)
    local _, top = Logic.tally(votes, round.n)
    return #top == 1 and top[1] == round.outsider
end

--- The outcome: { caught =, outsider_wins = } (a caught outsider wins if he then guesses the word).
function Logic.resolve(votes, round, guessed_word)
    local caught = Logic.caught(votes, round)
    return { caught = caught, outsider_wins = (not caught) or guessed_word == true }
end

--- Points for each player (list 1..n) for a resolved round.
function Logic.points(round, outcome)
    local p = {}
    for i = 1, round.n do
        if outcome.outsider_wins then p[i] = (i == round.outsider) and 2 or 0
        else p[i] = (i == round.outsider) and 0 or 1 end
    end
    return p
end

return Logic
