/* (c) Magnus Auvinen. See licence.txt in the root of the distribution for more information. */
/* If you are missing that file, acquire a complete release at teeworlds.com.                */

#ifndef ENGINE_SHARED_BINARY_NAMES_H
#define ENGINE_SHARED_BINARY_NAMES_H

#if defined(CONF_FAMILY_WINDOWS)
#define PLAT_EXT ".exe"
#else
#define PLAT_EXT ""
#endif

#define PLAT_CLIENT_EXEC "DDNet" PLAT_EXT
#define PLAT_SERVER_EXEC "DDNet-Server" PLAT_EXT

#endif