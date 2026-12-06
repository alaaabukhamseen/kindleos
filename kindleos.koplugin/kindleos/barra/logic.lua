-- برا السالفة ("outside the story"): everyone except one player knows the secret word. Rules, with no KOReader code.
--   * the Kindle picks a word and a random player to be "outside" (barra); everyone sees the category, only the others see the word
--   * the players talk (each describes the word without saying it), then everyone votes secretly for who is outside
--   * the outsider is caught when he alone has the most votes
--   * caught or not, the outsider then has to pick the secret word from a list of choices
--   * points: he picks the word = he gets 2; he is caught and picks wrong = every other player gets 1; he is not caught but
--     picks wrong = he gets 1
local Logic = {}

Logic.MIN_PLAYERS, Logic.MAX_PLAYERS = 3, 10

Logic.CATEGORIES = {
    ar = {
        { name = "أكلات", words = { "كبسة", "مندي", "مطبق", "شاورما", "كنافة", "فلافل", "برجر", "بيتزا", "مكرونة", "سمبوسة", "حمص", "فتة" } },
        { name = "أماكن", words = { "مطار", "مستشفى", "مدرسة", "مطعم", "سوق", "حديقة", "شاطئ", "مسجد", "مكتبة", "ملعب", "فندق", "سينما" } },
        { name = "حيوانات", words = { "جمل", "أسد", "فيل", "قطة", "دب", "صقر", "حصان", "ثعلب", "دلفين", "نمر", "حمار", "بطريق" } },
        { name = "مهن", words = { "طبيب", "معلم", "طيار", "شرطي", "مهندس", "طباخ", "حلاق", "نجار", "صحفي", "محامي", "سائق", "مزارع" } },
        { name = "أشياء", words = { "مفتاح", "مظلة", "ساعة", "نظارة", "كرسي", "مرآة", "شنطة", "مكيف", "ثلاجة", "جوال", "سيارة", "سرير" } },
        { name = "مدن", words = { "مكة", "دبي", "القاهرة", "الرياض", "باريس", "لندن", "طوكيو", "اسطنبول", "الكويت", "عمّان", "مسقط", "الدوحة" } },
        { name = "رياضة", words = { "كرة القدم", "سباحة", "تنس", "كرة السلة", "جري", "ملاكمة", "غوص", "فروسية", "رماية", "شطرنج", "بلياردو", "تزلج" } },
        { name = "شخصيات", words = { "سوبرمان", "بابا نويل", "سندريلا", "علاء الدين", "سندباد", "علي بابا", "الأميرة النائمة", "رجل العنكبوت", "الجني", "القرصان", "الساحر", "الفارس" } },
    },
    en = {
        { name = "Food", words = { "pizza", "burger", "sushi", "pasta", "falafel", "shawarma", "kabsa", "pancakes", "ice cream", "salad", "tacos", "steak" } },
        { name = "Places", words = { "airport", "hospital", "school", "restaurant", "supermarket", "park", "beach", "mosque", "library", "stadium", "hotel", "cinema" } },
        { name = "Animals", words = { "camel", "lion", "elephant", "cat", "bear", "falcon", "horse", "fox", "dolphin", "tiger", "donkey", "penguin" } },
        { name = "Jobs", words = { "doctor", "teacher", "pilot", "policeman", "engineer", "chef", "barber", "carpenter", "journalist", "lawyer", "driver", "farmer" } },
        { name = "Things", words = { "key", "umbrella", "watch", "glasses", "chair", "mirror", "suitcase", "air conditioner", "fridge", "phone", "car", "bed" } },
        { name = "Cities", words = { "Mecca", "Dubai", "Cairo", "Riyadh", "Paris", "London", "Tokyo", "Istanbul", "Kuwait City", "Amman", "Muscat", "Doha" } },
        { name = "Sports", words = { "football", "swimming", "tennis", "basketball", "running", "boxing", "diving", "horse riding", "archery", "chess", "billiards", "skiing" } },
        { name = "Characters", words = { "Superman", "Santa Claus", "Cinderella", "Aladdin", "Sinbad", "Ali Baba", "Sleeping Beauty", "Spider-Man", "the Genie", "the Pirate", "the Wizard", "the Knight" } },
    },
}

--- The category lists for a language: the ones the website sent, or the built-in ones.
--- The website sends { category =, words = } while the built-in lists use { name =, words = }; both become { name =, words = }.
function Logic.categories(language)
    local ok, packs = pcall(require, "kindleos.wordpacks")
    if ok then
        local list = packs.lists("barra", language)
        if list and #list > 0 then
            local out = {}
            for i, c in ipairs(list) do
                out[i] = { name = c.name or c.category, words = c.words }
            end
            return out
        end
    end
    return Logic.CATEGORIES[language]
end

--- A new round. language: "ar" or "en". category_index: 1..8, or nil for a random one. rng is math.random by default.
--- Returns { n =, language =, category =, word =, choices_from =, outsider = <player number> }.
function Logic.deal(n, category_index, rng, language)
    assert(n >= Logic.MIN_PLAYERS and n <= Logic.MAX_PLAYERS, "players")
    rng = rng or math.random
    language = language or "ar"
    local list = Logic.categories(language)
    local cat = list[category_index or rng(#list)]
    return { n = n, language = language, category = cat.name, word = cat.words[rng(#cat.words)], words = cat.words, outsider = rng(n) }
end

--- The choices the outsider picks from: `count` words of the same category, the real one among them, in random order.
function Logic.options(round, count, rng)
    rng = rng or math.random
    count = math.min(count or 8, #round.words)
    local others = {}
    for _, w in ipairs(round.words) do if w ~= round.word then others[#others + 1] = w end end
    for i = #others, 2, -1 do local j = rng(i); others[i], others[j] = others[j], others[i] end
    local list = { round.word }
    for i = 1, count - 1 do list[#list + 1] = others[i] end
    for i = #list, 2, -1 do local j = rng(i); list[i], list[j] = list[j], list[i] end
    return list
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

--- The outcome: { caught =, guessed =, outsider_wins = }. The outsider picks the word whether he was caught or not;
--- he wins when he picks the right one.
function Logic.resolve(votes, round, picked_correct)
    local caught = Logic.caught(votes, round)
    local guessed = picked_correct == true
    return { caught = caught, guessed = guessed, outsider_wins = guessed }
end

--- Points for each player (list 1..n): right word = 2 for the outsider; caught and wrong = 1 for each other player;
--- not caught but wrong = 1 for the outsider.
function Logic.points(round, outcome)
    local p = {}
    for i = 1, round.n do
        local outsider = i == round.outsider
        if outcome.guessed then p[i] = outsider and 2 or 0
        elseif outcome.caught then p[i] = outsider and 0 or 1
        else p[i] = outsider and 1 or 0 end
    end
    return p
end

return Logic
