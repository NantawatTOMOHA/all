-- P16.15 Civilian Life. Optional BTF adapter; no independent tick loop.
local T=WolfBond and WolfBond.DialogueExtension
if not T or not T.livingWorldInstalled or T.civilianInstalled then return end
T.civilianInstalled=true
local C={pending={},version="p16.16-r1"}
TDDUPCompat.CivilianLife=C
local function safe(fn,default) local ok,v=pcall(fn); if ok then return v end; return default end
local function now() return getGameTime():getWorldAgeHours() end
local function phase()
    local s=T.status()
    if s.btf and not s.full and s.phase~="Pending" then return s.phase end
end
local function pairNear(player)
    local bi=WolfBond.BondIdentity
    if not bi or not player then return nil end
    local pair=bi.getActivePairRecord()
    if not pair then return nil end
    local a=bi.findCharacterByKey(pair.spouseAKey)
    local b=bi.findCharacterByKey(pair.spouseBKey)
    if not a or not b or (a~=player and b~=player) then return nil end
    if a:isDead() or b:isDead() or a:isAsleep() or b:isAsleep() then return nil end
    if a:getZ()~=b:getZ() then return nil end
    local dx,dy=a:getX()-b:getX(),a:getY()-b:getY()
    if dx*dx+dy*dy>36 then return nil end
    local sa,sb=a:getCurrentSquare(),b:getCurrentSquare()
    if not sa or not sb or sa:getBuilding()~=sb:getBuilding() then return nil end
    return pair
end
local function key(pair) return tostring(pair.pairId or (tostring(pair.spouseAKey)..":"..tostring(pair.spouseBKey))) end
local function enqueue(topic,player)
    if not phase() then return end
    local pair=pairNear(player); if not pair then return end
    local id=key(pair)
    -- Bounded, transient reactions: one recent event per topic; no false memory across reloads.
    C.pending[topic]={pair=id,at=now()}
    C.lastEvent=topic
    local lw=TDDUPCompat.LivingWorldContinuity
    if lw then pcall(lw.recordCivilian,pair,topic) end
    print("[CompatSuite P16.16] civilian event="..topic)
end
local decks={
 grocery={{"What should we pick up while we're here?","Something for dinner and the basics.","Let's make a little list before we forget."},{"There are a few things I want to compare prices on.","Take your time. I'll look around too.","Good, no need to rush."}},
 bar={{"Want to sit for a while?","Maybe a drink and some conversation.","That sounds like a decent way to spend an evening."}},
 gym={{"What are you working on today?","A little strength work, if there's room.","I'll keep you company."}},
 arcade={{"Think you can beat my score?","Only one way to find out.","All right, friendly competition."}},
 pawnshop={{"There might be a bargain in here.","Let's compare prices before deciding.","Half the fun is looking."}},
 restaurant={{"Anything on the menu sound good?","Let's see what they have first.","I'm glad we have a little time to sit down."}},
 gasstation={{"Should we check the price of fuel?","Good idea. We can decide what we need.","Maybe grab a drink for the road too."}},
 pharmacy={{"Let's check if there's anything we need from here.","Good idea. We can ask at the counter.","No point buying things we won't use."}},
 clinic={{"I hope the wait isn't too long.","We can take our time if we need to.","Let's see how busy it is."}},
 hospital={{"Hospitals always feel busy.","Let's keep out of everyone's way.","Right. People have enough to deal with."}},
 hardware={{"Any projects you want to get supplies for?","Let's look at the tools first.","We can compare what they cost."}},
 clothing={{"Anything here catch your eye?","Maybe. Let's have a look.","We don't have to buy anything just because we're browsing."}},
 salon={{"Thinking of a change of hairstyle?","Maybe someday. I'm just looking.","Fair enough."}},
 bookstore={{"Want to browse the books for a bit?","Sure. There might be something interesting.","I'll meet you by the counter."}},
 bank={{"Should we take care of any banking while we're here?","Let's check what we need first.","Better to keep track of expenses."}},
 cinema={{"Wonder what's showing today.","We could check the listings.","Something light would be nice."}},
 liquor={{"Anything here look interesting?","Let's check prices before we decide.","Browsing is free, at least."}},
 video={{"Want to see what movies they've got?","Something funny would be good.","Let's look at the new releases."}},
 cafe={{"Feel like sitting down for a coffee?","A short break sounds good.","We can see what's on the menu."}},
 icecream={{"What flavor would you pick?","Something with chocolate, probably.","Hard to argue with that."}},
 bakery={{"Fresh bread sounds good right about now.","Let's see what they have today.","Maybe something sweet as well."}},
 laundromat={{"Laundry never seems to be finished.","At least we can get a few things done at once.","Then it's one less thing to think about."}},
 hotel={{"This looks like a place to stop and rest.","We could ask what a room costs.","Let's see what our options are."}},
 militarysurplus={{"Some interesting gear in here.","Let's stick to things we actually need.","Good plan."}},
 checkpoint={{"Let's see what instructions they're giving.","We should be patient and keep our distance.","Agreed."}},
 police={{"Let's see whether anyone can answer our questions.","We can wait if they're busy.","No need to get in the way."}},
 firehouse={{"Must be a busy job working here.","I hope they get some time to rest.","Let's not get in their way."}},
 church={{"It's nice to have a moment of quiet.","We can stay for a little while if you like.","Let's be respectful."}},
 graveyard={{"It's quiet here.","Makes you think about things, doesn't it?","Yeah. Let's take our time."}},
 farm={{"Look at all the work that goes into a place like this.","Makes you appreciate the food on the table.","It certainly does."}},
 warehouse={{"There's a lot of space in here.","Let's make sure we're allowed in this area.","Right, no wandering into someone's workplace."}},
 home={{"It's nice to have a quiet place to spend a little time.","We could make something to eat later.","Sounds good."}},
 trailer={{"A little place can be comfortable too.","It's what people make of it that matters.","Exactly."}},
 furniture={{"Which of these would you pick?","Something comfortable that doesn't cost a fortune.","That's a reasonable standard."}},
}
-- Additional civilian variants. The original location bag supplies the rotation.
local extra={
 liquor={{"Would you like to pick up something for the weekend?","Maybe a bottle of wine. Let's see the prices.","We can save it for a nice evening."},{"Those little cocktail umbrellas are amusing.","Planning a party?","Not yet. But they would look cute in a drink."},{"Anything you'd like to try sometime?","Let's look at the labels first.","No harm in browsing."}},
 gasstation={{"Do we need to fill up while we're here?","Let's check the gauge before we spend anything.","Good. We can grab a snack while we're stopped."},{"Fuel, a drink, and then we're on our way?","Sounds like a plan.","I like getting errands done in one trip."}},
 grocery={{"How about something fresh for dinner?","Let's look at what's on sale.","I like choosing things together."},{"Did you remember the shopping list?","We can work through it as we go.","Let's not forget breakfast for tomorrow."}},
 bar={{"It's nice to get out for a little while.","We could sit and talk if there's a free table.","No rush to leave."},{"What would you order here?","Something simple, probably.","I'm mostly here for the company."}},
 arcade={{"Which machine do you want to try first?","Something we can play together.","All right, let's see who's better."}},
 gym={{"Would you rather lift or do some cardio?","Let's see what's available.","We can each do our own thing and meet up after."}},
 pawnshop={{"Some of these things look almost new.","We should check the condition and the price.","Maybe we'll find something worthwhile."}},
 restaurant={{"We could share an appetizer if you're hungry.","Let's take a look at the menu.","I'm enjoying the chance to sit down."}},
 clothing={{"That color might suit you.","Maybe I'll try it on if there's time.","Only if you actually like it."}},
 cinema={{"Should we see a movie sometime?","Depends what's playing.","Let's check the showtimes."}},
 cafe={{"I could go for something warm to drink.","Let's see if there's a table free.","A little break would be nice."}},
 video={{"How about renting a movie for later?","Something we both want to watch.","We can look through the shelves."}},
 hardware={{"We should write down the measurements before buying anything.","Good point. I'd rather not make two trips.","Let's see what they carry."}},
 bank={{"Let's get the banking out of the way.","Then we can do something more interesting.","Agreed."}},
}
for kind,variants in pairs(extra) do for _,v in ipairs(variants) do table.insert(decks[kind],v) end end
-- P16.16 R1: six distinct civilian exchanges per registered community category.
local addedCivilian = {
 ["grocery"]={{"Should we get something for breakfast tomorrow?","Let's see what looks fresh.","Good idea."},{"Do you want to check the produce aisle?","Sure, we can decide what to cook.","I could use a change from the usual."}},
 ["bar"]={{"Would you prefer a booth or a seat at the counter?","A booth sounds quieter.","Let's see if one's free."},{"I wonder what music they play here in the evenings.","We could ask.","Might be worth coming back sometime."},{"Do you feel like staying for a little while?","If we have time, sure.","A break would be nice."}},
 ["gym"]={{"Should we start with a warm-up?","That's a good idea.","No need to rush into it."},{"Look at the weights over there.","We can check what's available.","Let's see how much room there is."},{"Do you prefer exercising in the morning or evening?","Depends on the day.","Fair enough."},{"Want to stretch a little before we leave?","Sure, if there's a spot.","My legs would appreciate it."}},
 ["arcade"]={{"Should we get some change for the machines?","Let's see how much a game costs.","I have a feeling this could get competitive."},{"I wonder which game has the best high score.","Let's have a look.","Those numbers might be hard to beat."},{"Would you try one of the racing games?","Sure, why not?","No complaints about my driving."},{"Which prize would you pick if you had enough tickets?","Something ridiculous, probably.","That's the spirit."}},
 ["pawnshop"]={{"Do you think they have any old records?","We can ask at the counter.","There might be something interesting."},{"Those watches look like they have seen a lot.","Let's check the prices.","I'm curious, not committed."},{"I wonder whether they test the electronics before selling them.","We can ask.","I'd rather know before paying."},{"Some of the tools here look useful.","Let's check their condition first.","A bargain should actually be a bargain."}},
 ["restaurant"]={{"Would you rather have something light or a full meal?","Let's see the menu.","I'm open to either."},{"A table away from the door might be nice.","We can ask if one's available.","Somewhere quiet would be lovely."},{"Should we try the special if they have one?","Depends what it is.","Fair enough."},{"I always like seeing what a new place serves.","There's usually something worth trying.","Let's take a look."}},
 ["gasstation"]={{"Do we need anything besides fuel?","Maybe a snack or a drink.","We can check before we leave."},{"Let's see what the fuel costs before we fill up.","Good idea.","No point guessing."},{"Would you like a stretch before we get going again?","A short break sounds good.","We have time."}},
 ["pharmacy"]={{"Should we check the toiletries while we're here?","Sure, let's see what we need.","Better than making another trip."},{"I wonder if they carry the kind of soap I like.","Let's look at the shelves.","It shouldn't take long."},{"Do we need any bandages for the cupboard?","We can check what they cost.","Useful to have around."},{"If there's a question about medicine, we can ask the pharmacist.","That's sensible.","No reason to guess."},{"Let's make sure we have the right size of everything.","Good point.","I don't want to exchange it later."}},
 ["clinic"]={{"I hope everyone here gets a little rest between appointments.","It must be tiring work.","Especially on a busy day."},{"Should we ask at reception?","Yes, that's probably the best place to start.","Let's wait our turn."},{"Do you think they take walk-ins?","We can ask.","I'd rather find out than assume."},{"Let's keep the hallway clear.","Of course.","People need to get through."},{"Waiting rooms always make time feel slower.","We can talk quietly while we're here.","That helps."}},
 ["hospital"]={{"There are so many different departments in a hospital.","We should check the signs.","Getting lost would be easy."},{"Let's keep our voices down near the patient rooms.","Of course.","People need their rest."},{"I wonder how long the staff shifts are.","Probably depends on the department.","It takes a lot of dedication."},{"Should we check the directory before going farther?","Good idea.","We don't want to wander into the wrong ward."},{"A place like this takes a lot of people to keep running.","It certainly does.","Easy to forget how much happens behind the scenes."}},
 ["hardware"]={{"Would you rather repair something or buy a replacement?","Depends on the cost.","Let's compare the options."},{"I like looking at the shelves of little fittings.","There must be a part for everything.","Almost everything."},{"Do we have the right size of screws?","Let's check before buying more.","Good plan."},{"Should we ask someone about the right paint?","That would save some guesswork.","I'd like the result to look decent."}},
 ["clothing"]={{"Do you prefer lighter clothes for summer?","Usually, when it's this warm.","Let's see what they have."},{"What do you think of that pattern?","It's interesting.","I'd want to try it before deciding."},{"Should we check the sale rack?","Sure, it can't hurt to look.","Maybe there's something worth trying."},{"Comfort matters more to me than a fancy label.","I can understand that.","Still, a nice color never hurts."}},
 ["salon"]={{"Would you ever try a completely different haircut?","Maybe, if I liked the idea.","No pressure."},{"I wonder what a trim costs here.","We can check the price list.","Good idea."},{"Do you prefer making appointments or just walking in?","Depends how busy they are.","We can ask."},{"Some of these hairstyles look quite elaborate.","They probably take a while.","I'd admire the patience."},{"Would you pick something easy to maintain?","Most days, yes.","That makes sense."}},
 ["bookstore"]={{"Do you like browsing fiction or nonfiction first?","Whatever catches my eye.","That's half the fun."},{"A good book would be nice for a quiet evening.","Let's see what they have.","No rush."},{"I wonder if they carry magazines too.","We can look near the counter.","I like seeing what's new."},{"Do you judge books by their covers?","Sometimes, but I read the description too.","That's probably wise."},{"Would you pick a paperback or a hardcover?","Depends on the price.","Fair enough."}},
 ["bank"]={{"Should we check what the hours are?","Yes, especially if we need to come back.","Good idea."},{"Keeping track of receipts can be such a chore.","It helps when bills come due.","True enough."},{"Do you think the teller can answer a question for us?","We can wait our turn.","No hurry."},{"It's easy to lose track of little expenses.","They add up quickly.","Worth keeping an eye on."}},
 ["cinema"]={{"Would you pick a comedy or an adventure film?","Depends what's showing.","Let's see the listings."},{"I wonder how much popcorn costs here.","Probably more than it should.","Still tempting."},{"Do you prefer the back row or somewhere in the middle?","Somewhere with a good view.","I can agree with that."},{"A matinee might be nice if we have time.","It could be quieter then.","Something to think about."}},
 ["liquor"]={{"I wonder if they carry any interesting mixers.","Let's see what is on the shelves.","We can compare prices."},{"Some of these labels are quite elaborate.","They certainly know how to catch your eye.","Doesn't mean we have to buy one."}},
 ["video"]={{"Should we check how long the rental lasts?","Good idea. We don't want late fees.","Exactly."},{"Do you ever pick movies just for the cover art?","Sometimes, if it looks interesting.","We could read the back first."},{"I wonder whether they have any old favorites.","Let's check the shelves.","A quiet movie night sounds nice."},{"Which aisle should we look in first?","Maybe comedy.","That works for me."}},
 ["cafe"]={{"Do you prefer coffee or tea today?","Depends what they've got.","Let's read the menu."},{"A seat by the window would be nice.","If there's one free.","We can look."},{"Would you like something small to eat with a drink?","Maybe a pastry.","That sounds good."},{"It's nice having somewhere to take a short break.","Especially on a busy day.","Let's enjoy the moment."}},
 ["icecream"]={{"Would you pick a cone or a cup?","A cup might be less messy.","Practical as always."},{"I wonder if they have any unusual flavors.","Let's read the board.","Maybe something worth trying."},{"How many scoops would you choose?","Depends how hungry I am.","That's fair."},{"Would you share a sundae?","If we both like the toppings.","We can decide together."},{"Ice cream sounds particularly good on a warm day.","It certainly does.","Let's see the prices."}},
 ["bakery"]={{"I wonder what time the bread comes out of the oven.","We could ask.","Fresh bread would be lovely."},{"Would you choose a pastry or a loaf?","Depends what we're in the mood for.","Let's look."},{"Do you prefer cakes with fruit or chocolate?","That's a difficult choice.","I thought it might be."},{"Some of the decorations look like a lot of work.","They must have a steady hand.","I admire that."},{"Should we see if they have rolls for later?","Good idea.","Something easy to serve."}},
 ["laundromat"]={{"Do we have enough change for the washers?","Let's check.","I'd hate to get halfway through and run out."},{"Would you rather wait here or do another errand?","Depends how long the cycle takes.","Let's see."},{"I always forget how many loads towels make.","They take up a surprising amount of space.","At least we can get them clean."},{"Should we sort the colors before starting?","Definitely.","No surprises when they come out."},{"I wonder what time this place closes.","We can check the sign.","Good to know for another day."}},
 ["hotel"]={{"Do you prefer a room away from the road?","Somewhere quiet would be nice.","We can ask."},{"I wonder what the checkout time is.","Let's find out at reception.","No sense rushing tomorrow."},{"Would you want to stop for breakfast before leaving?","Depends what's nearby.","We can look at the options."},{"It's nice having somewhere to rest while traveling.","Especially after a long day.","Let's see what they offer."},{"Should we ask about room rates before deciding?","Absolutely.","I'd rather know the cost up front."}},
 ["militarysurplus"]={{"Do you think they have sturdy work boots?","Let's check the sizes.","Comfort matters."},{"Some of this camping gear looks useful.","We should compare it with what we need.","Good plan."},{"I wonder what all these different patches mean.","We could read the labels.","Some interesting history there."},{"Would a durable bag be worth the price?","Depends how well it's made.","Let's look at the stitching."},{"Do you think they carry outdoor jackets?","We can ask.","Something practical would be nice."}},
 ["checkpoint"]={{"Do you see any posted instructions?","Let's check without getting in the way.","We can wait our turn."},{"Should we see whether the road is open?","That's a good idea.","We can choose another route if necessary."},{"Let's give the people working here some space.","Agreed.","No need to make things difficult."},{"I wonder whether there are any travel restrictions.","We can look for a notice.","Better to know first."},{"We can take a different road if this one is closed.","Let's find out before deciding.","Sounds good."}},
 ["police"]={{"Do you think there's a public desk here?","Let's check the signs.","We can wait if we need to."},{"It must be a demanding job dealing with the public.","I imagine it can be.","Patience goes a long way."},{"Let's stay in the public area.","Of course.","No reason to wander farther."},{"Should we find out where to report a problem?","We could ask.","Useful to know."},{"A lot of paperwork must go through here.","Probably more than we'd think.","That's part of the job."}},
 ["firehouse"]={{"Those trucks must take a lot of maintenance.","They have to be ready at any time.","That's a big responsibility."},{"I wonder whether they offer fire safety advice.","We can ask if anyone is free.","Could be useful."},{"Let's keep the vehicle bays clear.","Of course.","They might need to leave quickly."},{"It takes a lot of teamwork to do this job.","It certainly does.","I respect that."},{"Do you know where the public entrance is?","Let's check the signs.","No need to interrupt anyone."}},
 ["church"]={{"The architecture is interesting here.","It really is.","I like noticing details."},{"Would you like a quiet moment?","Sure, we have time.","Let's not disturb anyone."},{"I wonder whether they hold community events here.","We could check the noticeboard.","Might be interesting."},{"Places like this can bring people together.","They certainly can.","It's nice to have that."},{"Let's keep our voices low.","Of course.","It's a peaceful place."}},
 ["graveyard"]={{"Some of these stones look very old.","There is a lot of history here.","Makes you think."},{"Let's stay on the paths where we can.","Good idea.","We should be respectful."},{"It's a quiet place to walk for a moment.","Yes, it is.","No need to hurry."},{"I wonder how long this cemetery has been here.","The dates might give us an idea.","There are so many stories."},{"Would you like to stop for a moment?","Sure.","We can take our time."}},
 ["farm"]={{"I wonder what they grow here.","Depends on the season, I suppose.","We could look from the public path."},{"A place like this must start work early.","I imagine there's always something to do.","It takes dedication."},{"Do you think they sell produce directly?","We can look for a sign.","Fresh vegetables would be nice."},{"There must be a lot of equipment to maintain.","And a lot of planning.","Makes me appreciate the work."},{"Let's leave gates as we find them.","Of course.","We shouldn't disturb anyone's animals or crops."}},
 ["warehouse"]={{"I wonder how they keep track of all the stock.","Probably a system of labels and paperwork.","It must take organization."},{"Let's stick to the areas we're allowed to enter.","Good idea.","We don't want to get in anyone's way."},{"It must take quite a crew to move everything here.","Especially the heavy loads.","A lot of coordination."},{"Do you think there's a reception office?","Let's check the signs.","That would be the right place to ask."},{"Those loading bays need plenty of room.","Let's keep them clear.","Absolutely."}},
 ["home"]={{"What would you like to do with the rest of the day?","We could take it easy for a while.","That sounds nice."},{"A little music would be nice later.","We could put something on.","Good idea."},{"Do you feel like making something to eat?","Maybe in a little while.","No hurry."},{"I like having a moment without a schedule.","Me too.","It's nice to be able to talk."},{"Would you rather read or watch something later?","Either sounds relaxing.","We can decide when we get there."}},
 ["trailer"]={{"You can do quite a lot with a small space.","It's all in how you arrange it.","True."},{"A little light makes a place feel more welcoming.","Especially by the windows.","I like that."},{"It's interesting how everything fits into such a compact space.","You have to be organized.","A useful skill."},{"A comfortable chair can make all the difference.","Agreed.","No need for anything extravagant."},{"I wonder how these rooms are laid out.","They're designed to use the space well.","Makes sense."}},
 ["furniture"]={{"Would you pick a soft couch or a firm one?","Somewhere in between.","We can compare."},{"That table looks like it would fit a small room.","Measurements would tell us.","Let's not rely on guessing."},{"Do you like matching furniture?","Sometimes a mix looks better.","I can see that."},{"I wonder whether they deliver larger pieces.","We could ask.","Some of these look heavy."},{"Which lamp would you choose?","Something with a warm light.","That would be nice."}},
 ["school"]={{"I wonder what the timetable looks like here.","Probably a busy day for the teachers.","It takes patience."},{"Those classrooms must be lively when lessons are going on.","I can imagine.","Let's keep the noise down."},{"Should we check the office if we need directions?","That's the best place to ask.","No wandering into classrooms."},{"I always liked looking at school noticeboards.","There is usually a lot going on.","Community events too."},{"Do you think they have a library here?","We can check the signs.","A good place to study."},{"A school takes a lot of people to keep it running.","Teachers and support staff alike.","It's important work."}},
 ["daycare"]={{"It's nice seeing spaces designed for little ones.","Everything is made to fit their size.","A lot of thought goes into it."},{"I wonder how many children they look after here.","The staff must stay busy.","It takes a lot of energy."},{"Those little chairs are rather cute.","They're certainly not made for us.","Definitely not."},{"Let's keep the entrance clear for parents.","Good idea.","People have enough to carry."},{"There must be a schedule for meals and activities.","Children do well with a routine.","Makes sense."},{"I hope the staff get a chance to take breaks.","Looking after children is demanding.","Very true."}},
 ["office"]={{"I wonder what kind of work they do here.","Probably several different jobs.","Offices can be busy places."},{"Let's check where visitors are supposed to go.","Reception is usually a good start.","Right."},{"All those desks must make for a lot of paperwork.","Somebody has to keep it organized.","That's a job in itself."},{"Do you prefer a quiet office or a lively one?","Somewhere in the middle.","I understand that."},{"I wonder when everyone gets to take lunch.","Depends on the workplace.","A break would be welcome."},{"Let's leave people to their work.","Of course.","No need to interrupt."}},
 ["postoffice"]={{"Do you need to mail anything while we're here?","Let's think before we leave.","Better than coming back later."},{"I wonder what a stamp costs now.","We can check at the counter.","Good idea."},{"Should we ask about sending a package?","Yes, they can tell us what we need.","Let's wait our turn."},{"There must be a lot of sorting to do every day.","Imagine all the different addresses.","It takes care."},{"Do you prefer writing letters or making phone calls?","Depends who I'm keeping in touch with.","Fair enough."},{"Let's see what the collection times are.","Useful to know.","Especially if we're in a hurry."}},
 ["garage"]={{"Should we ask what a service would cost?","Good idea. Better to get a price first.","No surprises."},{"I wonder how long a repair would take.","Depends what needs doing.","We can ask."},{"Let's stay out of the work bays.","Agreed.","They need space to move around."},{"A reliable car is worth taking care of.","Definitely.","Maintenance can save trouble later."},{"Do you think they check tires here?","We can find out.","Useful before a long drive."},{"There must be a tool for nearly every job.","That's what it looks like.","I'd never remember where they all go."}},
 ["factory"]={{"I wonder what they manufacture here.","We can check the signs.","It would be interesting to know."},{"A place this size must employ quite a few people.","And need a lot of coordination.","Certainly."},{"Let's stick to the designated visitor areas.","Absolutely.","No getting near the machinery."},{"I wonder how many shifts they run.","Could be more than one.","Keeping production going takes effort."},{"Those work areas must have strict safety rules.","For good reason.","We should respect them."},{"It's easy to forget where everyday products come from.","A lot of work goes into them.","That's true."}},
 ["butcher"]={{"What cut would you choose for dinner?","Let's see what's available.","Something we can cook well."},{"Should we ask about the price per pound?","Good idea.","That makes comparing easier."},{"Do you think they can cut something to order?","We can ask.","Might save some work later."},{"A little deli food would make an easy lunch.","Let's see what they carry.","Sounds nice."},{"I wonder what their specials are today.","The counter might have a list.","Let's look."},{"We should keep anything chilled on the way home.","Absolutely.","No extra errands after that."}},
 ["gardenstore"]={{"Would you grow flowers or vegetables if you had the space?","Maybe a little of both.","That sounds lovely."},{"These plants must need different amounts of sunlight.","We could read the labels.","Good idea."},{"I wonder which herbs would grow well this time of year.","We can ask someone.","Fresh herbs would be nice."},{"Should we compare the prices of pots?","Sure.","We don't need anything fancy."},{"A few flowers can brighten a room.","They certainly can.","Even a small arrangement."},{"Gardening seems like a nice way to spend an afternoon.","Especially when the weather cooperates.","We could try it sometime."}},
 ["sportinggoods"]={{"Would you rather go hiking or fishing sometime?","Both sound interesting.","We could see what equipment costs."},{"Those bags look useful for a day outdoors.","Let's compare the sizes.","A comfortable one matters."},{"I wonder which shoes would be best for walking a long way.","We can ask.","I'd rather not end up with sore feet."},{"Should we check the camping section?","Sure.","Just to see what's there."},{"Do you like spending time outdoors in summer?","When it isn't too hot.","Fair enough."},{"Some of this equipment looks quite expensive.","Let's check what we'd actually use.","No need to buy everything."}},
 ["gunstore"]={{"Let's look around only if the shop allows visitors here.","Of course.","We'll respect their rules."},{"I wonder whether they sell outdoor clothing as well.","We can check.","Something durable might be useful."},{"The staff probably have a lot of safety procedures.","For good reason.","Let's follow their instructions."},{"Should we ask at the counter before looking more closely?","Yes.","Better to be respectful."},{"Some of the accessories look quite specialized.","Probably for different activities.","I wouldn't guess what they're for."},{"We don't have to buy anything just because we're browsing.","Agreed.","Let's keep to what we came for."}},
 ["jewelry"]={{"Which kind of jewelry do you like best?","Something simple, usually.","I can see the appeal."},{"Some of these pieces must take a lot of skill to make.","Look at the tiny details.","Very impressive."},{"Should we check the prices before getting too interested?","Definitely.","Window shopping is free."},{"Do you prefer gold tones or silver tones?","Depends on the design.","Fair enough."},{"I wonder whether they repair watches here.","We can ask.","Useful to know."},{"That display catches the light nicely.","They've arranged it well.","It certainly draws your eye."}},
 ["tattoo"]={{"Some of these designs must take hours.","That's a lot of concentration.","I admire the steady hand."},{"Would you ever consider a tattoo?","Maybe, if the design meant something.","It's a personal choice."},{"I wonder how they plan a custom design.","Probably talk it through first.","That makes sense."},{"The artwork is interesting to look at.","There are a lot of different styles.","Something for different tastes."},{"Let's ask before looking through any portfolios.","Good idea.","We shouldn't interrupt an appointment."},{"I imagine keeping everything clean is a big part of this work.","Absolutely.","It has to be taken seriously."}},
 ["electronics"]={{"I wonder what the latest radios cost.","We can compare a few models.","No need to pick the first one."},{"Would you rather have a simple appliance or one with more features?","Simple is usually fine.","Less to go wrong."},{"Some of these displays are quite impressive.","They certainly want us to notice them.","That's their job."},{"Should we ask about a warranty before buying anything?","Good idea.","It can matter later."},{"Do you think they repair older electronics?","We can ask at the counter.","Might save money."},{"Let's see if they carry the right batteries.","Sure.","Better to check the size first."}},
 ["library"]={{"Would you like to browse for a while?","Sure, let's keep our voices down.","Of course."},{"I wonder what the borrowing rules are.","We can ask at the desk.","Good idea."},{"A library is a nice place for a quiet afternoon.","It certainly is.","No need to hurry."},{"What kind of book would you look for first?","Something interesting to read later.","Let's see what is on the shelves."},{"Do you think they have local newspapers here?","We can check.","I like keeping up with things."},{"It's impressive how many books they have to organize.","And keep track of.","It must take a good system."}},
 ["petstore"]={{"I wonder what supplies they carry for different pets.","Let's have a look.","There must be quite a variety."},{"Some of these toys look rather funny.","I can imagine a pet enjoying them.","Definitely."},{"Do you prefer cats or dogs?","Hard to choose.","They have their own personalities."},{"Let's not disturb any animals that might be here.","Agreed.","We should ask before touching anything."},{"I wonder how much it costs to care for a pet properly.","Food and care add up.","It's worth thinking about."},{"Those little bowls come in so many colors.","They certainly do.","Somebody enjoys choosing them."}},
 ["musicstore"]={{"What kind of music would you look for first?","Something I could listen to on a quiet evening.","Let's browse."},{"I wonder whether they sell used records.","We can ask.","There might be a bargain."},{"Would you ever learn to play an instrument?","Maybe if I had enough time.","It could be fun."},{"Some of these album covers are quite imaginative.","They certainly catch your eye.","Half the fun of browsing."},{"Should we see what new releases they have?","Sure.","I'm curious."},{"I like places where people can talk about music.","There's always something new to discover.","Exactly."}}
}
for kind, variants in pairs(addedCivilian) do
    decks[kind]=decks[kind] or {}
    for _,v in ipairs(variants) do table.insert(decks[kind],v) end
end
local communityLabels = {
 ["grocery"]="grocery store",
 ["bar"]="bar",
 ["gym"]="gym",
 ["arcade"]="arcade",
 ["pawnshop"]="pawn shop",
 ["restaurant"]="restaurant",
 ["gasstation"]="fuel station",
 ["pharmacy"]="pharmacy",
 ["clinic"]="clinic",
 ["hospital"]="hospital",
 ["hardware"]="hardware shop",
 ["clothing"]="clothing shop",
 ["salon"]="salon",
 ["bookstore"]="bookshop",
 ["bank"]="bank",
 ["cinema"]="cinema",
 ["liquor"]="liquor store",
 ["video"]="video rental shop",
 ["cafe"]="cafe",
 ["icecream"]="ice cream shop",
 ["bakery"]="bakery",
 ["laundromat"]="laundromat",
 ["hotel"]="hotel",
 ["militarysurplus"]="surplus shop",
 ["checkpoint"]="checkpoint",
 ["police"]="police station",
 ["firehouse"]="fire station",
 ["church"]="church",
 ["graveyard"]="cemetery",
 ["farm"]="farm",
 ["warehouse"]="warehouse",
 ["home"]="house",
 ["trailer"]="trailer",
 ["furniture"]="furniture shop",
 ["school"]="school",
 ["daycare"]="daycare center",
 ["office"]="office building",
 ["postoffice"]="post office",
 ["garage"]="repair garage",
 ["factory"]="factory",
 ["butcher"]="butcher shop",
 ["gardenstore"]="garden shop",
 ["sportinggoods"]="sporting goods shop",
 ["gunstore"]="gun shop",
 ["jewelry"]="jewelry shop",
 ["tattoo"]="tattoo studio",
 ["electronics"]="electronics shop",
 ["library"]="library",
 ["petstore"]="pet shop",
 ["musicstore"]="music shop"
}
local communityPostCollapse = {
 ["bar"]={{"If this bar still has any clean glasses, we could check their condition.","Only if the area is clear.","Agreed."},{"There might be some bar towels worth checking here.","Let's look before deciding.","No need to carry things we cannot use."},{"I wonder if any sealed bottles survived in here.","We can check from somewhere safe.","Good plan."},{"Could there be useful chairs somewhere in this building?","Possibly. We should not count on it.","Right."},{"If we find tables here, let's see whether they are in usable condition.","Makes sense.","We can leave anything damaged."},{"It would be nice to sit and talk without checking the doors.","Maybe we can have that kind of evening at home.","I would like that."}},
 ["gym"]={{"If this gym still has any exercise mats, we could check their condition.","Only if the area is clear.","Agreed."},{"There might be some weights worth checking here.","Let's look before deciding.","No need to carry things we cannot use."},{"I wonder if any towels survived in here.","We can check from somewhere safe.","Good plan."},{"Could there be useful water bottles somewhere in this building?","Possibly. We should not count on it.","Right."},{"If we find benches here, let's see whether they are in usable condition.","Makes sense.","We can leave anything damaged."},{"A place to exercise would still be useful.","If we can make it safe.","Keeping strong matters."}},
 ["bank"]={{"If this bank still has any paper, we could check their condition.","Only if the area is clear.","Agreed."},{"There might be some pens worth checking here.","Let's look before deciding.","No need to carry things we cannot use."},{"I wonder if any folders survived in here.","We can check from somewhere safe.","Good plan."},{"Could there be useful desk lamps somewhere in this building?","Possibly. We should not count on it.","Right."},{"If we find chairs here, let's see whether they are in usable condition.","Makes sense.","We can leave anything damaged."},{"Money means something very different now.","We still have to be careful with what we have.","That much has not changed."}},
 ["cinema"]={{"If this cinema still has any seats, we could check their condition.","Only if the area is clear.","Agreed."},{"There might be some posters worth checking here.","Let's look before deciding.","No need to carry things we cannot use."},{"I wonder if any clean cups survived in here.","We can check from somewhere safe.","Good plan."},{"Could there be useful flashlights somewhere in this building?","Possibly. We should not count on it.","Right."},{"If we find batteries here, let's see whether they are in usable condition.","Makes sense.","We can leave anything damaged."},{"Imagine hearing a film playing in here again.","A quiet evening like that would be nice.","Maybe someday."}},
 ["school"]={{"If this school still has any books, we could check their condition.","Only if the area is clear.","Agreed."},{"There might be some notebooks worth checking here.","Let's look before deciding.","No need to carry things we cannot use."},{"I wonder if any desks survived in here.","We can check from somewhere safe.","Good plan."},{"Could there be useful chalk somewhere in this building?","Possibly. We should not count on it.","Right."},{"If we find maps here, let's see whether they are in usable condition.","Makes sense.","We can leave anything damaged."},{"A school seems so different in a world like this.","We can take a moment if it is safe.","Then let's see if there are any useful sports equipment."}},
 ["daycare"]={{"If this daycare center still has any blankets, we could check their condition.","Only if the area is clear.","Agreed."},{"There might be some picture books worth checking here.","Let's look before deciding.","No need to carry things we cannot use."},{"I wonder if any clean towels survived in here.","We can check from somewhere safe.","Good plan."},{"Could there be useful cups somewhere in this building?","Possibly. We should not count on it.","Right."},{"If we find storage boxes here, let's see whether they are in usable condition.","Makes sense.","We can leave anything damaged."},{"A daycare center seems so different in a world like this.","We can take a moment if it is safe.","Then let's see if there are any useful toys."}},
 ["office"]={{"If this office building still has any paper, we could check their condition.","Only if the area is clear.","Agreed."},{"There might be some pens worth checking here.","Let's look before deciding.","No need to carry things we cannot use."},{"I wonder if any folders survived in here.","We can check from somewhere safe.","Good plan."},{"Could there be useful batteries somewhere in this building?","Possibly. We should not count on it.","Right."},{"If we find desk lamps here, let's see whether they are in usable condition.","Makes sense.","We can leave anything damaged."},{"An office building seems so different in a world like this.","We can take a moment if it is safe.","Then let's see if there are any useful filing cabinets."}},
 ["postoffice"]={{"If this post office still has any envelopes, we could check their condition.","Only if the area is clear.","Agreed."},{"There might be some paper worth checking here.","Let's look before deciding.","No need to carry things we cannot use."},{"I wonder if any packing tape survived in here.","We can check from somewhere safe.","Good plan."},{"Could there be useful boxes somewhere in this building?","Possibly. We should not count on it.","Right."},{"If we find bags here, let's see whether they are in usable condition.","Makes sense.","We can leave anything damaged."},{"A post office seems so different in a world like this.","We can take a moment if it is safe.","Then let's see if there are any useful pens."}},
 ["garage"]={{"If this repair garage still has any wrenches, we could check their condition.","Only if the area is clear.","Agreed."},{"There might be some jacks worth checking here.","Let's look before deciding.","No need to carry things we cannot use."},{"I wonder if any spare parts survived in here.","We can check from somewhere safe.","Good plan."},{"Could there be useful oil somewhere in this building?","Possibly. We should not count on it.","Right."},{"If we find tire tools here, let's see whether they are in usable condition.","Makes sense.","We can leave anything damaged."},{"A repair garage seems so different in a world like this.","We can take a moment if it is safe.","Then let's see if there are any useful flashlights."}},
 ["factory"]={{"If this factory still has any work gloves, we could check their condition.","Only if the area is clear.","Agreed."},{"There might be some tools worth checking here.","Let's look before deciding.","No need to carry things we cannot use."},{"I wonder if any fasteners survived in here.","We can check from somewhere safe.","Good plan."},{"Could there be useful metal stock somewhere in this building?","Possibly. We should not count on it.","Right."},{"If we find containers here, let's see whether they are in usable condition.","Makes sense.","We can leave anything damaged."},{"A factory seems so different in a world like this.","We can take a moment if it is safe.","Then let's see if there are any useful work lights."}},
 ["butcher"]={{"If this butcher shop still has any cutting boards, we could check their condition.","Only if the area is clear.","Agreed."},{"There might be some knives worth checking here.","Let's look before deciding.","No need to carry things we cannot use."},{"I wonder if any wrapped dry goods survived in here.","We can check from somewhere safe.","Good plan."},{"Could there be useful clean trays somewhere in this building?","Possibly. We should not count on it.","Right."},{"If we find food containers here, let's see whether they are in usable condition.","Makes sense.","We can leave anything damaged."},{"A butcher shop seems so different in a world like this.","We can take a moment if it is safe.","Then let's see if there are any useful aprons."}},
 ["gardenstore"]={{"If this garden shop still has any seeds, we could check their condition.","Only if the area is clear.","Agreed."},{"There might be some pots worth checking here.","Let's look before deciding.","No need to carry things we cannot use."},{"I wonder if any hand tools survived in here.","We can check from somewhere safe.","Good plan."},{"Could there be useful watering cans somewhere in this building?","Possibly. We should not count on it.","Right."},{"If we find soil here, let's see whether they are in usable condition.","Makes sense.","We can leave anything damaged."},{"A garden shop seems so different in a world like this.","We can take a moment if it is safe.","Then let's see if there are any useful plant labels."}},
 ["sportinggoods"]={{"If this sporting goods shop still has any backpacks, we could check their condition.","Only if the area is clear.","Agreed."},{"There might be some water bottles worth checking here.","Let's look before deciding.","No need to carry things we cannot use."},{"I wonder if any camping tools survived in here.","We can check from somewhere safe.","Good plan."},{"Could there be useful fishing gear somewhere in this building?","Possibly. We should not count on it.","Right."},{"If we find boots here, let's see whether they are in usable condition.","Makes sense.","We can leave anything damaged."},{"A sporting goods shop seems so different in a world like this.","We can take a moment if it is safe.","Then let's see if there are any useful rain jackets."}},
 ["gunstore"]={{"If this gun shop still has any work gloves, we could check their condition.","Only if the area is clear.","Agreed."},{"There might be some cleaning supplies worth checking here.","Let's look before deciding.","No need to carry things we cannot use."},{"I wonder if any storage cases survived in here.","We can check from somewhere safe.","Good plan."},{"Could there be useful ear protection somewhere in this building?","Possibly. We should not count on it.","Right."},{"If we find eye protection here, let's see whether they are in usable condition.","Makes sense.","We can leave anything damaged."},{"A gun shop seems so different in a world like this.","We can take a moment if it is safe.","Then let's see if there are any useful outdoor clothing."}},
 ["jewelry"]={{"If this jewelry shop still has any watch batteries, we could check their condition.","Only if the area is clear.","Agreed."},{"There might be some small tools worth checking here.","Let's look before deciding.","No need to carry things we cannot use."},{"I wonder if any clean cloths survived in here.","We can check from somewhere safe.","Good plan."},{"Could there be useful boxes somewhere in this building?","Possibly. We should not count on it.","Right."},{"If we find magnifiers here, let's see whether they are in usable condition.","Makes sense.","We can leave anything damaged."},{"A jewelry shop seems so different in a world like this.","We can take a moment if it is safe.","Then let's see if there are any useful display trays."}},
 ["tattoo"]={{"If this tattoo studio still has any sealed gloves, we could check their condition.","Only if the area is clear.","Agreed."},{"There might be some paper worth checking here.","Let's look before deciding.","No need to carry things we cannot use."},{"I wonder if any clean towels survived in here.","We can check from somewhere safe.","Good plan."},{"Could there be useful disinfectant somewhere in this building?","Possibly. We should not count on it.","Right."},{"If we find storage trays here, let's see whether they are in usable condition.","Makes sense.","We can leave anything damaged."},{"A tattoo studio seems so different in a world like this.","We can take a moment if it is safe.","Then let's see if there are any useful lamps."}},
 ["electronics"]={{"If this electronics shop still has any batteries, we could check their condition.","Only if the area is clear.","Agreed."},{"There might be some radios worth checking here.","Let's look before deciding.","No need to carry things we cannot use."},{"I wonder if any wire survived in here.","We can check from somewhere safe.","Good plan."},{"Could there be useful tools somewhere in this building?","Possibly. We should not count on it.","Right."},{"If we find chargers here, let's see whether they are in usable condition.","Makes sense.","We can leave anything damaged."},{"An electronics shop seems so different in a world like this.","We can take a moment if it is safe.","Then let's see if there are any useful lamps."}},
 ["library"]={{"If this library still has any books, we could check their condition.","Only if the area is clear.","Agreed."},{"There might be some maps worth checking here.","Let's look before deciding.","No need to carry things we cannot use."},{"I wonder if any reference manuals survived in here.","We can check from somewhere safe.","Good plan."},{"Could there be useful paper somewhere in this building?","Possibly. We should not count on it.","Right."},{"If we find pencils here, let's see whether they are in usable condition.","Makes sense.","We can leave anything damaged."},{"A library seems so different in a world like this.","We can take a moment if it is safe.","Then let's see if there are any useful reading lamps."}},
 ["petstore"]={{"If this pet shop still has any pet food, we could check their condition.","Only if the area is clear.","Agreed."},{"There might be some bowls worth checking here.","Let's look before deciding.","No need to carry things we cannot use."},{"I wonder if any leads survived in here.","We can check from somewhere safe.","Good plan."},{"Could there be useful clean bedding somewhere in this building?","Possibly. We should not count on it.","Right."},{"If we find containers here, let's see whether they are in usable condition.","Makes sense.","We can leave anything damaged."},{"A pet shop seems so different in a world like this.","We can take a moment if it is safe.","Then let's see if there are any useful brushes."}},
 ["musicstore"]={{"If this music shop still has any records, we could check their condition.","Only if the area is clear.","Agreed."},{"There might be some sheet music worth checking here.","Let's look before deciding.","No need to carry things we cannot use."},{"I wonder if any instrument cases survived in here.","We can check from somewhere safe.","Good plan."},{"Could there be useful batteries somewhere in this building?","Possibly. We should not count on it.","Right."},{"If we find cables here, let's see whether they are in usable condition.","Makes sense.","We can leave anything damaged."},{"A music shop seems so different in a world like this.","We can take a moment if it is safe.","Then let's see if there are any useful clean cloths."}}
}
local communityAliases = {
 ["school"]={"school","classroom","schoolclassroom","schoollibrary","schooloffice","schoolhallway","schoolgym","schoolstorage"},
 ["daycare"]={"daycare","daycarecenter","daycareclassroom","daycarestorage","preschool","nurseryclassroom"},
 ["office"]={"officebuilding","businessoffice","corporateoffice","officecubicles","officefloor","officeworkroom","officecomplex"},
 ["postoffice"]={"postoffice","postofficestorage","postofficelobby","postcounter","postaloffice","mailroom","postalstorage"},
 ["garage"]={"mechanic","mechanicshop","mechanicstorage","mechanicgarage","mechanicroom","mechanics","autoshop","autorepair","autogarage","carrepair","tirestore","tyrestore"},
 ["factory"]={"factory","factorystorage","factoryfloor","factoryoffice","manufacturing","plantfloor","productionfloor","industrialfactory"},
 ["butcher"]={"butcher","butchershop","butcherstore","butcherstorage","meatmarket","meatstore","deli","delistore","delicatessen"},
 ["gardenstore"]={"gardenstore","gardenshop","gardencenter","gardencentre","gardenstorage","gardenstorestorage","plantstore","flowershop","florist","flowerstore"},
 ["sportinggoods"]={"sportstore","sportsstore","sportinggoods","sportinggoodsstore","sportinggoodsstorage","sportsstorage","sportshop","campingstore","campingshop","huntingstore","fishingstore","fishingshop","outdoorsstore"},
 ["gunstore"]={"gunstore","gunshop","gunstorestorage","gunshopstorage","firearmsstore","firearmsstorage","huntinggunstore"},
 ["jewelry"]={"jewelrystore","jewellerystore","jewelryshop","jewelleryshop","jewelry","jewelrydisplay","jewelrystorage","jeweler","jeweller","watchstore"},
 ["tattoo"]={"tattoo","tattooshop","tattooparlor","tattooparlour","tattoostudio","tattoostorage"},
 ["electronics"]={"electronicsstore","electronicstore","electronicsshop","electronicsstorage","computerstore","computershop","radiostore","hifistore","appliancestore","appliancecenter"},
 ["library"]={"library","publiclibrary","librarybooks","libraryoffice","librarystorage","libraryreadingroom"},
 ["petstore"]={"petstore","petshop","petstorage","petstorestorage","aquariumshop","petsupplystore"},
 ["musicstore"]={"musicstore","musicshop","recordstore","recordshop","musicstorage","instrumentstore","musicalinstrumentstore"},
 ["bar"]={"bar","pub","tavern","barroom","barstorage","bar_kitchen","barcountertwiggy"},
 ["gym"]={"gym","fitness","fitnesscenter","gymnasium","fitnessroom"},
 ["bank"]={"bank","bankoffice","bankvault"},
 ["cinema"]={"cinema","theatre","theater","movietheater","movietheatre"},
 ["restaurant"]={"pizzawhirled","pizza","burger","spiffo","spiffos","seafoodkitchen","kitchen_crepe","hotdogstand"},
 ["clothing"]={"clothes","clothesstorage"},
 ["furniture"]={"furniturestorage"},
 ["clinic"]={"medicalstorage"},
 ["salon"]={"barber","barberstorage"},
 ["firehouse"]={"firestorage","fireman"},
 ["hotel"]={"motelroomoccupied"},
 ["grocery"]={"grocery","gigamart"},
 ["gasstation"]={"gasstationstore","gasstationstorage","fuelstore"},
 ["video"]={"movierentalstorage"}
}
C.communityDecks=decks
C.communityPostCollapse=communityPostCollapse
C.communityAliases=communityAliases

local fuel={fossoil=true,gas2go=true,gasstation=true,gasstore=true,gasstorage=true,fuelstation=true,petrolstation=true}
T.locationCategory=function(kind,room,zoneName,zoneType)
    if not phase() then return nil end
    local function norm(s) return tostring(s or ""):lower():gsub("[^%w]", "") end
    if (kind==nil or kind=="grocery" or kind=="gasstation") and (fuel[norm(room)] or fuel[norm(zoneName)] or fuel[norm(zoneType)]) then return "gasstation" end
    return nil
end
T.locationLines=function(kind,pair,index)
    local p=phase(); if not p then return nil end
    local deck=decks[kind]
    if not deck then return {"Let's see what this place is like.","We can take a look together.","No need to rush."} end
    local i=((tonumber(index) or 1)-1)%#deck+1
    local name=communityLabels[kind] or "place"
    -- Keep local-specific topics, but avoid claiming a business is open or an event was witnessed.
    if kind=="home" or kind=="trailer" then
        if p=="Quarantine" then return {"It might be a good day to stay in.","We can check the news before making plans.","Let's take it as it comes."} end
        if p=="Chaos" or p=="Collapse" or p=="LocalAftermath" then return {"Let's see whether this place is still safe to spend time in.","We should check before settling down.","Agreed."} end
    end
    if kind=="graveyard" or kind=="checkpoint" or kind=="farm" then
        if p=="Quarantine" then return {"Do you think there are any restrictions around here?","Let's look for any instructions.","We can change our route if necessary."} end
    end
    if p=="Alarm" then
        if i<=3 then return deck[i] end
        if kind=="hospital" or kind=="pharmacy" or kind=="clinic" then
            return {"I wonder if the "..name.." is busier than usual.","Could be. Let's not jump to conclusions.","We can give people room."}
        end
        return {"I wonder whether the news will affect this "..name..".","We can check if anything has changed.","No need to assume the worst."}
    elseif p=="Quarantine" then
        if i%2==0 then return {"Do you think the "..name.." has different hours now?","Let's check for any notices.","We can change our plans if we need to."} end
        return {"I hope we can still use this "..name..".","Let's see what restrictions apply here.","We'll respect them."}
    elseif p=="Chaos" or p=="Collapse" or p=="LocalAftermath" then
        if i%2==0 then return {"I wonder whether anyone is still looking after this "..name..".","We should not assume either way.","Let's see what's actually happening."} end
        return {"Let's be careful around this "..name..".","Agreed. We don't know what's changed here.","We'll use our judgment."}
    end
    return deck[i]
end

local oldAllowed=T.allowed
T.allowed=function(scene)
    if type(scene)=="table" and scene.source=="TDDUP_CivilianLife" and not phase() then return false,"civilian_phase_ended" end
    return oldAllowed(scene)
end
local oldCandidates=T.candidates
local content={
 purchase={"That purchase went through.","Good. Let's keep track of what we still need."},
 expensive={"That was a fair amount of money to spend.","Let's make sure it was worth it and keep an eye on the budget."},
 wage={"Good, the pay came through.","It's nice to have something to show for the time spent."},
 morning={"Any plans for today?","We can figure out what needs doing first."},
 afternoon={"How's your day going so far?","Not bad. It's nice to have a little time to talk."},
 evening={"What do you feel like doing this evening?","Something relaxing would be nice."},
 errands={"Anything else we should do while we're out?","Let's see what needs doing, then we can call it a day."},
 meal={"What sounds good to eat later?","Something simple. I'm not too particular today."},
 leisure={"It's nice getting a little time away from the usual routine.","Agreed. We don't have to fill every minute with something."},
}
local relationship={spouse="I'm glad we get to spend time together, {partner}.",lover="I'm glad you're here, {partner}.",romantic_interest="I've enjoyed spending time with you.",close_friend="It's good having you around.",friend="It's good to catch up.",acquaintance="Thanks for keeping me company.",stranger="Thanks for the company.",estranged="We can take things one step at a time."}
local function candidate(results,pair,cf,topic,reason,cooldown)
    local stage=cf.getRelationshipStage(pair)
    local id="tddup_civilian_"..topic.."_"..tostring(stage)
    local pd=WolfBond.PairedDialogue
    if not pd.getScene(id) then
        local lines={}
        local texts={content[topic][1],content[topic][2],relationship[stage] or relationship.stranger,"Yeah. Let's take it as it comes."}
        for i,text in ipairs(texts) do lines[i]={speaker=i%2==1 and "spouseA" or "spouseB",text=text,lineId=id.."_"..i,idea=id.."_"..i} end
        cf.registerScene(id,{category="civilian_life",subcategory=id,source="TDDUP_CivilianLife",severity=1,minRelationshipStage=stage,maxRelationshipStage=stage,oncePerPair=false,cooldownMinutes=cooldown,familyCareAllowed=false,lines=lines})
    end
    if pd.canPlay(id,pair) then results[#results+1]={id=id,category="civilian_life",severity=1,reason=reason,cooldown=cooldown} end
end
T.candidates=function(pair,cf)
    local results=oldCandidates(pair,cf)
    local p=phase(); if not p then C.pending={}; return results end
    local player=(getSpecificPlayer and getSpecificPlayer(0)) or getPlayer()
    if not safe(function() return pairNear(player)~=nil end,false) then return results end
    local time=now()
    for _,topic in ipairs({"expensive","purchase","wage"}) do
        local e=C.pending[topic]
        if e then
            if time<e.at or time-e.at>2 or e.pair~=key(pair) then C.pending[topic]=nil
            else candidate(results,pair,cf,topic,"confirmed_civilian_event",60) end
        end
    end
    if p=="Normal" or p=="Alarm" or p=="Quarantine" then
        local h=getGameTime():getTimeOfDay()
        local choices=h<12 and {"morning","errands"} or h<18 and {"afternoon","leisure","errands"} or {"evening","meal","leisure"}
        local topic=choices[math.floor(time/2)%#choices+1]
        candidate(results,pair,cf,topic,"civilian_idle",180)
    end
    return results
end
local function install()
    if not BTF then return end
    -- Register additional room aliases only if the BTF integration is enabled.
    local LC=WolfBond.LocationChatter
    if LC and LC.registerCategory and not C.placesInstalled then
        local categories, mapped, failed=0,0,0
        for kind,pool in pairs(communityPostCollapse) do
            local ok,why=LC.registerCategory(kind,pool,pool)
            if ok or why=="already_registered" then categories=categories+1 else failed=failed+1 end
        end
        for kind,names in pairs(communityAliases) do
            for _,name in ipairs(names) do
                local ok=LC.registerRoomType(name,kind)
                if ok then mapped=mapped+1 else failed=failed+1 end
            end
        end
        if LC.state then LC.state.buildingClassificationCache={} end
        C.placesInstalled=failed==0
        C.communityRegistration={categories=categories,aliases=mapped,failed=failed}
        print("[CompatSuite P16.16 R1 Community] extraCategories="..categories.." aliases="..mapped.." failures="..failed)

    end
    local sw=BTF.ShopWindow
    if sw and type(sw.show)=="function" and not C.shopInstalled then
        C.shopInstalled=true
        local orig=sw.show
        sw.show=function(payload,...)
            local r=orig(payload,...)
            if type(payload)=="table" and tonumber(payload.bought)==1 and (tonumber(payload.paidTotal) or 0)>0 then
                pcall(enqueue,tonumber(payload.paidTotal)>=50 and "expensive" or "purchase",(getSpecificPlayer and getSpecificPlayer(0)) or getPlayer())
            end
            return r
        end
    end
    local j=BTF.Jobs
    if j and type(j.report)=="function" and not C.jobInstalled then
        C.jobInstalled=true
        local orig=j.report
        j.report=function(player,job,...)
            local paid=orig(player,job,...)
            if tonumber(paid) and paid>0 and BTF.Town and BTF.Town.Shops then pcall(enqueue,"wage",player) end
            return paid
        end
    end
    local cf=WolfBond.ChatterFramework
    if cf and not C.playInstalled then
        C.playInstalled=true
        local orig=cf.playScene
        cf.playScene=function(id,opts,...)
            local ok,why=orig(id,opts,...)
            if ok==true then
                for _,topic in ipairs({"expensive","purchase","wage"}) do
                    if tostring(id):find("tddup_civilian_"..topic.."_",1,true)==1 then C.pending[topic]=nil end
                end
            end
            return ok,why
        end
    end
    local report=TDDUP and TDDUP.Console and TDDUP.Console.originalPrint or print
    report("[CompatSuite P16.16] CivilianLife shop="..tostring(C.shopInstalled).." wages="..tostring(C.jobInstalled).." places="..tostring(C.placesInstalled))
end
if Events and Events.OnGameStart then Events.OnGameStart.Add(function() local ok,err=pcall(install); if not ok then print("[CompatSuite P16.16] install error: "..tostring(err)) end end) end
function TDDUP_CivilianLife_Status()
    print("[CompatSuite P16.16] shop="..tostring(C.shopInstalled).." wages="..tostring(C.jobInstalled).." lastEvent="..tostring(C.lastEvent).." phase="..tostring(phase()))
    return C
end

function TDDUP_CivilianLife_ThreatAudit()
    local report=TDDUP and TDDUP.Console and TDDUP.Console.originalPrint or print
    local player=(getSpecificPlayer and getSpecificPlayer(0)) or getPlayer()
    if not player then return end
    local list=getCell():getZombieList()
    local counts={protected=0,eligible=0,dead=0}
    for i=0,list:size()-1 do
        local z=list:get(i)
        if z and z:getZ()==player:getZ() then
            local dx,dy=z:getX()-player:getX(),z:getY()-player:getY()
            if dx*dx+dy*dy<=900 then
                local dead=safe(function() return z:isDead() end,false)
                local protected=safe(function() return T.protectedActor(z) end,false)
                local class=dead and "dead" or protected and "protected" or "eligible"
                counts[class]=counts[class]+1
                if class=="eligible" and counts.eligible<=12 then
                    local id=safe(function() return BTF.Npc.getNpcId(z) end,nil)
                    local target=safe(function() return z:getTarget() end,nil)
                    report("[CompatSuite P16.16] eligible actor x="..tostring(z:getX()).." y="..tostring(z:getY()).." BTFid="..tostring(id).." target="..tostring(target))
                end
            end
        end
    end
    report("[CompatSuite P16.16] threat audit radius=30 protected="..counts.protected.." eligible="..counts.eligible.." dead="..counts.dead)
    return counts
end

function TDDUP_CommunityLife_Status()
    local count, exchanges=0,0
    for kind,pool in pairs(decks) do count=count+1; exchanges=exchanges+#pool end
    local r=C.communityRegistration or {}
    print("[CompatSuite P16.16 R1 Community] civilianCategories="..count.." exchanges="..exchanges.." aliases="..tostring(r.aliases).." failures="..tostring(r.failed).." phase="..tostring(phase()))
    return {categories=count,exchanges=exchanges,registration=r}
end
return C
