// the settings the friends tab keeps on the phone

package com.mochyy.mochymusic.social

import androidx.datastore.preferences.core.booleanPreferencesKey
import androidx.datastore.preferences.core.stringPreferencesKey

/** a different supabase project than the one built in, typed into the friends tab's settings (blank uses the built-in one) */
val SocialServerUrlKey = stringPreferencesKey("social_server_url")
val SocialServerKeyKey = stringPreferencesKey("social_server_key")

/** online, idle, do not disturb or appear offline, as SocialStatus names */
val SocialStatusKey = stringPreferencesKey("social_status")

/** when off, friends see your status but not the song */
val SocialShareListeningKey = booleanPreferencesKey("social_share_listening")

/** which version of your profile picture friends already have, so it's only sent again after a change */
val SocialAvatarSentKey = stringPreferencesKey("social_avatar_sent")

/** the badge the server gave this account ("owner" for re:play's owner), kept so it shows before friends connects */
val SocialBadgeKey = stringPreferencesKey("social_badge")

/** the card look friends already have (like AURORA, or CUSTOM|280,200,1), so it's only sent again after a change */
val SocialCardSentKey = stringPreferencesKey("social_card_sent")
/** your profile showcase as json: favorites, profile song, badges, name style */
val SocialShowcaseKey = stringPreferencesKey("social_showcase")
val SocialShowcaseSentKey = stringPreferencesKey("social_showcase_sent")

/** the banner friends can already open (like xmas:SnowyNight or own:1734.gif), so it's only sent again after a change */
val SocialBannerSentKey = stringPreferencesKey("social_banner_sent")

/** which songs Blend last sent and when, so your taste is sent at most every few hours */
val SocialTasteSentKey = stringPreferencesKey("social_taste_sent")

/** Blends saved to your library, one per line: who's in it, its playlist, and the day it was last mixed */
val SocialSavedBlendsKey = stringPreferencesKey("social_saved_blends")

/** a heads up when a friend starts listening */
val SocialPingsKey = booleanPreferencesKey("social_pings")

/** friends whose pings you muted, by id, comma separated: no heads up when they press play or send you a song */
val SocialMutedPingsKey = stringPreferencesKey("social_muted_pings")

/** songs friends sent you, newest first, as json (only on this phone) */
val SocialInboxKey = stringPreferencesKey("social_inbox")
