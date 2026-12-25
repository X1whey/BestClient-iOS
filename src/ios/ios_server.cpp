#include "ios_server.h"

#include <base/fs.h>
#include <base/io.h>
#include <base/log.h>
#include <base/logger.h>
#include <base/mem.h>
#include <base/str.h>
#include <base/time.h>

#include <engine/console.h>
#include <engine/engine.h>
#include <engine/http.h>
#include <engine/map.h>
#include <engine/server.h>
#include <engine/server/antibot.h>
#include <engine/server/databases/connection.h>
#include <engine/server/server.h>
#include <engine/server/server_logger.h>
#include <engine/shared/assertion_logger.h>
#include <engine/shared/config.h>
#include <engine/storage.h>

#include <game/server/bestclient/training_server.h>
#include <game/version.h>

#include <atomic>
#include <mutex>
#include <memory>
#include <vector>

bool IsInterrupted()
{
	return false;
}

static CServer *s_pEmbeddedServer = nullptr;

static void IosServerDiag(const char *pMessage)
{
	char aDir[IO_MAX_PATH_LENGTH];
	aDir[0] = '\0';
	fs_storage_path("DDNet", aDir, sizeof(aDir));
	char aPath[IO_MAX_PATH_LENGTH];
	if(aDir[0] != '\0')
		str_format(aPath, sizeof(aPath), "%s/local_server_diag.log", aDir);
	else
		str_copy(aPath, "local_server_diag.log");
	IOHANDLE File = io_open(aPath, IOFLAG_APPEND);
	if(File)
	{
		char aLine[512];
		str_format(aLine, sizeof(aLine), "%s\n", pMessage);
		io_write(File, aLine, str_length(aLine));
		io_close(File);
	}
}
static std::atomic<bool> s_ConfigMutationInProgress{false};
static std::atomic<bool> s_EmbeddedServerRunning{false};

extern "C" bool IosEmbeddedServerConfigMutationInProgress()
{
	return s_ConfigMutationInProgress.load();
}

extern "C" bool IosEmbeddedServerIsRunningFlag()
{
	return s_EmbeddedServerRunning.load();
}
static std::mutex s_EmbeddedServerMutex;

extern "C" void IosStopEmbeddedServer()
{
	IosServerDiag("IosStopEmbeddedServer: requested");
	std::lock_guard<std::mutex> Lock(s_EmbeddedServerMutex);
	if(s_pEmbeddedServer != nullptr)
	{
		s_pEmbeddedServer->RequestStop();
	}
}

extern "C" int IosRunEmbeddedServer(int argc, const char **argv)
{
	IosServerDiag("IosRunEmbeddedServer: start");
	static std::shared_ptr<ILogger> s_pLogger = log_logger_noop();
	log_set_scope_logger(s_pLogger.get());
	IosServerDiag("IosRunEmbeddedServer: scope logger set");

	CConfig SavedConfig = g_Config;

	CServer *pServer = CreateServer();
	pServer->SetLoggers(std::shared_ptr<ILogger>(log_logger_noop()), std::shared_ptr<ILogger>(log_logger_noop()));
	IosServerDiag("IosRunEmbeddedServer: server created");
	{
		std::lock_guard<std::mutex> Lock(s_EmbeddedServerMutex);
		s_pEmbeddedServer = pServer;
	}

	IKernel *pKernel = IKernel::Create();
	pKernel->RegisterInterface(pServer);

	std::shared_ptr<CFutureLogger> pFutureConsoleLogger = std::make_shared<CFutureLogger>();
	IEngine *pEngine = CreateEngine(GAME_NAME, pFutureConsoleLogger);
	pKernel->RegisterInterface(pEngine);

	IStorage *pStorage = CreateStorage(IStorage::EInitializationType::SERVER, argc, argv);
	if(pStorage == nullptr)
	{
		IosServerDiag("IosRunEmbeddedServer: storage null");
		delete pKernel;
		{
			std::lock_guard<std::mutex> Lock(s_EmbeddedServerMutex);
			s_pEmbeddedServer = nullptr;
		}
		return -1;
	}
	IosServerDiag("IosRunEmbeddedServer: storage created");
	pKernel->RegisterInterface(pStorage);

	std::shared_ptr<CFutureLogger> pFutureFileLogger = std::make_shared<CFutureLogger>();
	std::shared_ptr<CFutureLogger> pFutureAssertionLogger = std::make_shared<CFutureLogger>();

	IConsole *pConsole = CreateConsole(CFGFLAG_SERVER | CFGFLAG_ECON).release();
	pKernel->RegisterInterface(pConsole);

	IConfigManager *pConfigManager = CreateConfigManager();
	pKernel->RegisterInterface(pConfigManager);

	IEngineHttp *pEngineHttp = CreateEngineHttp();
	pKernel->RegisterInterface(pEngineHttp);
	pKernel->RegisterInterface(static_cast<IHttp *>(pEngineHttp), false);

	IEngineAntibot *pEngineAntibot = CreateEngineAntibot();
	pKernel->RegisterInterface(pEngineAntibot);
	pKernel->RegisterInterface(static_cast<IAntibot *>(pEngineAntibot), false);

	IGameServer *pGameServer = CreateGameServer();
	pKernel->RegisterInterface(pGameServer);

	s_ConfigMutationInProgress.store(true);
	pEngine->Init();
	pConsole->Init();
	pConfigManager->Init();
	// Server initialization above resets the shared g_Config to defaults.
	// Restore the client's config immediately so the client thread never
	// observes default values while the embedded server is running.
	g_Config = SavedConfig;
	s_ConfigMutationInProgress.store(false);

	pServer->RegisterCommands();

	const bool Training = argc > 1 && str_comp(argv[1], "--bc-training-v1") == 0;
	if(Training)
	{
		IosServerDiag("IosRunEmbeddedServer: training path");
		if(argc != 4 || !TrainingServer().Configure(pStorage, argv[2], argv[3]))
		{
			IosServerDiag("IosRunEmbeddedServer: training config failed");
			delete pKernel;
			{
				std::lock_guard<std::mutex> Lock(s_EmbeddedServerMutex);
				s_pEmbeddedServer = nullptr;
			}
			return -1;
		}
	}
	else
	{
		if(pStorage->FileExists(AUTOEXEC_SERVER_FILE, IStorage::TYPE_ALL))
		{
			pConsole->ExecuteFile(AUTOEXEC_SERVER_FILE, IConsole::CLIENT_ID_UNSPECIFIED);
		}
		else
		{
			pConsole->ExecuteFile(AUTOEXEC_FILE, IConsole::CLIENT_ID_UNSPECIFIED);
		}
	}

	if(!Training && argc > 1)
	{
		pConsole->ParseArguments(argc - 1, &argv[1]);
	}

	pConfigManager->SetReadOnly("sv_max_clients", true);
	pConfigManager->SetReadOnly("sv_test_cmds", true);
	pConfigManager->SetReadOnly("sv_rescue", true);
	pConfigManager->SetReadOnly("sv_port", true);
	pConfigManager->SetReadOnly("bindaddr", true);
	pConfigManager->SetReadOnly("logfile", true);

	if(Training)
	{
		char aSvName[sizeof(g_Config.m_SvName)];
		char aSvMap[sizeof(g_Config.m_SvMap)];
		char aSvPortFile[sizeof(g_Config.m_SvPortFile)];
		char aBindaddr[sizeof(g_Config.m_Bindaddr)];
		char aSvRegister[sizeof(g_Config.m_SvRegister)];
		char aPassword[sizeof(g_Config.m_Password)];
		char aSvRconPassword[sizeof(g_Config.m_SvRconPassword)];
		int SvPort = g_Config.m_SvPort;
		char aSvSqliteFile[sizeof(g_Config.m_SvSqliteFile)];
		int SvIpv4Only = g_Config.m_SvIpv4Only;
		int SvSixup = g_Config.m_SvSixup;
		int SvMaxClients = g_Config.m_SvMaxClients;
		int SvMaxClientsPerIp = g_Config.m_SvMaxClientsPerIp;

		str_copy(aSvName, g_Config.m_SvName);
		str_copy(aSvMap, g_Config.m_SvMap);
		str_copy(aSvPortFile, g_Config.m_SvPortFile);
		str_copy(aBindaddr, g_Config.m_Bindaddr);
		str_copy(aSvRegister, g_Config.m_SvRegister);
		str_copy(aPassword, g_Config.m_Password);
		str_copy(aSvRconPassword, g_Config.m_SvRconPassword);
		str_copy(aSvSqliteFile, g_Config.m_SvSqliteFile);

		g_Config = SavedConfig;

		str_copy(g_Config.m_SvName, aSvName);
		str_copy(g_Config.m_SvMap, aSvMap);
		str_copy(g_Config.m_SvPortFile, aSvPortFile);
		str_copy(g_Config.m_Bindaddr, aBindaddr);
		str_copy(g_Config.m_SvRegister, aSvRegister);
		str_copy(g_Config.m_Password, aPassword);
		str_copy(g_Config.m_SvRconPassword, aSvRconPassword);
		g_Config.m_SvPort = SvPort;
		str_copy(g_Config.m_SvSqliteFile, aSvSqliteFile);
		g_Config.m_SvIpv4Only = SvIpv4Only;
		g_Config.m_SvSixup = SvSixup;
		g_Config.m_SvMaxClients = SvMaxClients;
		g_Config.m_SvMaxClientsPerIp = SvMaxClientsPerIp;
	}

	pFutureFileLogger->Set(log_logger_noop());
	pFutureAssertionLogger->Set(log_logger_noop());

	auto pServerLogger = std::make_shared<CServerLogger>(pServer);
	pEngine->SetAdditionalLogger(pServerLogger);

	IosServerDiag("IosRunEmbeddedServer: starting Run");
	s_EmbeddedServerRunning.store(true);
	int Ret = pServer->Run();
	s_EmbeddedServerRunning.store(false);
	IosServerDiag("IosRunEmbeddedServer: Run returned");

	pServerLogger->OnServerDeletion();

	// Restore only server-flagged variables from the captured client config.
	// This reverts temporary server values (ports, maps, passwords, ...) while
	// preserving any client settings changed during the run.
	pConfigManager->VisitVariables([](SConfigVariable *pVar, void *pUserData) {
		const CConfig *pSaved = static_cast<const CConfig *>(pUserData);
		if(!(pVar->m_Flags & CFGFLAG_SERVER))
			return;
		if(pVar->m_Type == SConfigVariable::VAR_INT)
		{
			auto *p = static_cast<SIntConfigVariable *>(pVar);
			const size_t Offset = reinterpret_cast<const char *>(p->m_pVariable) - reinterpret_cast<const char *>(&g_Config);
			*p->m_pVariable = *reinterpret_cast<const int *>(reinterpret_cast<const char *>(pSaved) + Offset);
		}
		else if(pVar->m_Type == SConfigVariable::VAR_COLOR)
		{
			auto *p = static_cast<SColorConfigVariable *>(pVar);
			const size_t Offset = reinterpret_cast<const char *>(p->m_pVariable) - reinterpret_cast<const char *>(&g_Config);
			*p->m_pVariable = *reinterpret_cast<const unsigned *>(reinterpret_cast<const char *>(pSaved) + Offset);
		}
		else if(pVar->m_Type == SConfigVariable::VAR_STRING)
		{
			auto *p = static_cast<SStringConfigVariable *>(pVar);
			const size_t Offset = reinterpret_cast<const char *>(p->m_pStr) - reinterpret_cast<const char *>(&g_Config);
			str_copy(p->m_pStr, reinterpret_cast<const char *>(pSaved) + Offset, p->m_MaxSize);
		}
	}, &SavedConfig);

	{
		std::lock_guard<std::mutex> Lock(s_EmbeddedServerMutex);
		s_pEmbeddedServer = nullptr;
	}

	delete pKernel;

	char aRetMsg[128];
	str_format(aRetMsg, sizeof(aRetMsg), "IosRunEmbeddedServer: finished ret=%d", Ret);
	IosServerDiag(aRetMsg);
	return Ret;
}
