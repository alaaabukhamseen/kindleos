-- Word lists for Hangman: { { category = "...", words = { ... } }, ... }. Arabic words are written without diacritics.
-- (tests/hangman_test.lua checks that every word only uses letters that are on the keyboard.)
local Words = {}

Words.english = {
    { category = "Animals", words = { "elephant", "giraffe", "dolphin", "penguin", "kangaroo", "crocodile", "butterfly", "squirrel", "octopus", "camel", "falcon", "hedgehog", "leopard", "zebra" } },
    { category = "Food", words = { "pizza", "chocolate", "sandwich", "pancake", "watermelon", "spaghetti", "strawberry", "cheese", "coffee", "avocado", "pineapple", "omelette", "dates", "hummus" } },
    { category = "Countries", words = { "egypt", "morocco", "japan", "brazil", "canada", "germany", "jordan", "kuwait", "norway", "turkey", "argentina", "australia", "indonesia", "tunisia" } },
    { category = "Jobs", words = { "teacher", "doctor", "engineer", "pilot", "farmer", "dentist", "carpenter", "firefighter", "journalist", "pharmacist", "electrician", "architect", "librarian", "baker" } },
    { category = "Things", words = { "umbrella", "telescope", "bicycle", "lantern", "suitcase", "keyboard", "mirror", "backpack", "compass", "candle", "notebook", "blanket", "ladder", "bookshelf" } },
}

Words.arabic = {
    { category = "حيوانات", words = { "جمل", "أسد", "فيل", "زرافة", "دلفين", "نمر", "حصان", "ثعلب", "سلحفاة", "عصفور", "غزال", "صقر", "فراشة", "أرنب" } },
    { category = "أكل", words = { "كبسة", "فلافل", "شاورما", "حمص", "تمر", "قهوة", "بطيخ", "مندي", "كنافة", "عصير", "برتقال", "مكرونة", "سمبوسة", "لقيمات" } },
    { category = "دول", words = { "مصر", "السعودية", "الكويت", "قطر", "المغرب", "تونس", "الأردن", "عمان", "اليابان", "البرازيل", "تركيا", "العراق", "لبنان", "الإمارات" } },
    { category = "مهن", words = { "معلم", "طبيب", "مهندس", "طيار", "مزارع", "صيدلي", "نجار", "شرطي", "محاسب", "طباخ", "حداد", "ممرض", "صحفي", "خياط" } },
    { category = "أشياء", words = { "مظلة", "كرسي", "مفتاح", "مرآة", "هاتف", "كتاب", "ساعة", "نظارة", "حقيبة", "سيارة", "شمعة", "سرير", "مكتبة", "قلم" } },
}

return Words
