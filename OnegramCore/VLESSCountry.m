#import "VLESSCountry.h"

NSString *VLESSTitleWithoutFlag(NSString *name, NSString **code)
{
    NSUInteger length = name.length;
    for (NSUInteger i = 0; i + 3 < length; i++)
    {
        unichar high = [name characterAtIndex:i], low = [name characterAtIndex:i + 1];
        unichar nextHigh = [name characterAtIndex:i + 2], nextLow = [name characterAtIndex:i + 3];
        if (high != 0xD83C || nextHigh != 0xD83C || low < 0xDDE6 || low > 0xDDFF || nextLow < 0xDDE6 || nextLow > 0xDDFF)
            continue;
        unichar letters[2] = { (unichar)('A' + low - 0xDDE6), (unichar)('A' + nextLow - 0xDDE6) };
        if (code != NULL)
            *code = [NSString stringWithCharacters:letters length:2];
        NSString *title = [name stringByReplacingCharactersInRange:NSMakeRange(i, 4) withString:@""];
        title = [title stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        return title.length != 0 ? title : name;
    }
    return name;
}

NSString *VLESSCountryCodeForName(NSString *name)
{
    static NSArray *countries = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        countries = [@[
        @[@"NL", @"netherlands", @"holland", @"amsterdam", @"нидерланд", @"голланд", @"амстердам"],
        @[@"DE", @"germany", @"frankfurt", @"berlin", @"герман", @"франкфурт", @"берлин"],
        @[@"FI", @"finland", @"helsinki", @"финлянд", @"хельсинк"],
        @[@"SE", @"sweden", @"stockholm", @"швеци", @"стокгольм"],
        @[@"PL", @"poland", @"warsaw", @"польш", @"варшав"],
        @[@"LV", @"latvia", @"riga", @"латви", @"рига"],
        @[@"LT", @"lithuania", @"vilnius", @"литв", @"вильнюс"],
        @[@"EE", @"estonia", @"tallinn", @"эстони", @"таллин"],
        @[@"RU", @"russia", @"moscow", @"росси", @"москв"],
        @[@"KZ", @"kazakhstan", @"almaty", @"казах", @"алмат"],
        @[@"TR", @"turkey", @"turkiye", @"türkiye", @"istanbul", @"турци", @"стамбул"],
        @[@"AE", @"emirates", @"dubai", @"эмират", @"дубай"],
        @[@"JP", @"japan", @"tokyo", @"япони", @"токио"],
        @[@"SG", @"singapore", @"сингапур"],
        @[@"HK", @"hong kong", @"hongkong", @"гонконг"],
        @[@"CA", @"canada", @"toronto", @"канад", @"торонто"],
        @[@"AU", @"australia", @"sydney", @"австрали", @"сидне"],
        @[@"CH", @"switzerland", @"zurich", @"швейцари", @"цюрих"],
        @[@"AT", @"austria", @"vienna", @"австри", @"вена"],
        @[@"IT", @"italy", @"milan", @"итали", @"милан"],
        @[@"ES", @"spain", @"madrid", @"испани", @"мадрид"],
        @[@"CZ", @"czech", @"prague", @"чехи", @"прага"],
        @[@"RO", @"romania", @"bucharest", @"румыни", @"бухарест"],
        @[@"MD", @"moldova", @"chisinau", @"молдов", @"кишин"],
        @[@"UA", @"ukraine", @"kyiv", @"kiev", @"украин", @"киев"],
        @[@"BG", @"bulgaria", @"sofia", @"болгари", @"софия"],
        @[@"HU", @"hungary", @"budapest", @"венгри", @"будапешт"],
        @[@"NO", @"norway", @"oslo", @"норвеги", @"осло"],
        @[@"DK", @"denmark", @"copenhagen", @"дани", @"копенгаген"],
        @[@"IE", @"ireland", @"dublin", @"ирланди", @"дублин"],
        @[@"IS", @"iceland", @"reykjavik", @"исланди", @"рейкьявик"],
        @[@"PT", @"portugal", @"lisbon", @"португали", @"лиссабон"],
        @[@"GR", @"greece", @"athens", @"греци", @"афин"],
        @[@"RS", @"serbia", @"belgrade", @"серби", @"белград"],
        @[@"IL", @"israel", @"tel aviv", @"израил", @"тель-авив"],
        @[@"ID", @"indonesia", @"jakarta", @"индонези", @"джакарт"],
        @[@"IN", @"india", @"mumbai", @"инди", @"мумба"],
        @[@"KR", @"korea", @"seoul", @"коре", @"сеул"],
        @[@"TW", @"taiwan", @"taipei", @"тайван", @"тайбэй"],
        @[@"BR", @"brazil", @"sao paulo", @"бразили", @"сан-паулу"],
        @[@"AR", @"argentina", @"buenos aires", @"аргентин"],
        @[@"MX", @"mexico", @"мексик"],
        @[@"GE", @"georgia", @"tbilisi", @"грузи", @"тбилиси"],
        @[@"AM", @"armenia", @"yerevan", @"армени", @"ереван"],
        @[@"AZ", @"azerbaijan", @"baku", @"азербайджан", @"баку"],
        @[@"BY", @"belarus", @"minsk", @"беларус", @"белорус", @"минск"],
        @[@"UZ", @"uzbekistan", @"tashkent", @"узбекистан", @"ташкент"],
        @[@"KG", @"kyrgyz", @"bishkek", @"кыргыз", @"киргиз", @"бишкек"],
        @[@"CY", @"cyprus", @"кипр"],
        @[@"LU", @"luxembourg", @"люксембург"],
        @[@"BE", @"belgium", @"brussels", @"бельги", @"брюссел"],
        @[@"SK", @"slovakia", @"bratislava", @"словаки", @"братислав"],
        @[@"SI", @"slovenia", @"ljubljana", @"словени", @"любляна"],
        @[@"HR", @"croatia", @"zagreb", @"хорвати", @"загреб"],
        @[@"FR", @"france", @"paris", @"франци", @"париж"],
        @[@"GB", @"united kingdom", @"britain", @"england", @"london", @"великобритани", @"англи", @"лондон"],
        @[@"US", @"united states", @"america", @"new york", @"los angeles", @"chicago", @"dallas", @"miami", @"сша", @"америк", @"нью-йорк", @"лос-анджелес"]
    ] retain];
    });

    NSString *lowercase = [name lowercaseString];
    for (NSArray *country in countries)
    {
        for (NSUInteger i = 1; i < country.count; i++)
        {
            if ([lowercase rangeOfString:[country objectAtIndex:i]].location != NSNotFound)
                return [country objectAtIndex:0];
        }
    }

    NSMutableSet *codes = [NSMutableSet set];
    for (NSArray *country in countries)
        [codes addObject:[country objectAtIndex:0]];
    for (NSString *token in [name componentsSeparatedByCharactersInSet:[[NSCharacterSet letterCharacterSet] invertedSet]])
    {
        if ([token isEqualToString:@"UK"])
            return @"GB";
        if ([codes containsObject:token])
            return token;
    }
    return nil;
}
