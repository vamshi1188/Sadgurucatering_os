package app

import (
	"context"
	"database/sql"
	"fmt"
	"net/http"

	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/auth"
	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/config"
	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/dashboard"
	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/db"
	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/events"
	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/finance"
	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/finance/owners"
	financeReport "github.com/vamshi1188/Sadgurucatering_os/backend/internal/finance/report"
	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/httpserver"
	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/logger"
	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/middleware"
	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/migrations"
	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/router"
	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/workers"
)

type App struct {
	Config     config.Config
	Logger     *logger.Logger
	HTTPServer *httpserver.Server
	DB         *db.DB
	Auth       *auth.Handler
}

func New(cfg config.Config) *App {
	appLogger := logger.New(nil, cfg.LogLevel)

	authHandler := auth.New()

	handler := buildHTTPHandler(
		nil,
		authHandler,
		nil,
		nil,
		nil,
		nil,
		nil,
		appLogger,
		cfg.HTTP.FrontendOrigin,
	)

	return &App{
		Config: cfg,
		Logger: appLogger,
		Auth:   authHandler,
		HTTPServer: httpserver.New(
			cfg.HTTP.Host,
			cfg.HTTP.Port,
			handler,
		),
	}
}

func buildHTTPHandler(
	database *sql.DB,
	authHandler *auth.Handler,
	eventHandler *events.Handler,
	financeHandler *finance.Handler,
	dashboardHandler *dashboard.Handler,
	financeReportHandler *financeReport.Handler,
	workerHandler *workers.Handler,
	appLogger *logger.Logger,
	frontendOrigin string,
) http.Handler {
	handler := router.NewWithWorkers(
		authHandler,
		eventHandler,
		financeHandler,
		dashboardHandler,
		financeReportHandler,
		workerHandler,
	)

	if database != nil {
		private := http.NewServeMux()
		owners.Register(private, database)
		handler = router.WithOwnerFinance(handler, authHandler.RequireOwner(private))
	}
	return middleware.Chain(
		handler,
		middleware.RequestID,
		middleware.Recovery,
		middleware.SecurityHeaders,
		middleware.CORS(frontendOrigin),
		middleware.RequestLogger(appLogger),
	)
}

func (a *App) Run() error {
	a.Logger.Info(
		"application starting",
		"app", a.Config.App.Name,
		"version", a.Config.App.Version,
		"environment", a.Config.Environment,
		"host", a.Config.HTTP.Host,
		"port", a.Config.HTTP.Port,
	)

	if a.Config.Database.URL == "" {
		return fmt.Errorf("database configuration is required")
	}

	database, err := db.Open(a.Config.Database.URL)
	if err != nil {
		return fmt.Errorf("initialize database: %w", err)
	}

	a.DB = database

	a.Logger.Info("database connection established")

	if err := migrations.Up(
		a.Config.Database.URL,
		a.Config.Migrations.Path,
	); err != nil {
		_ = a.DB.Close()
		return fmt.Errorf("run database migrations: %w", err)
	}

	a.Logger.Info(
		"database migrations completed",
		"path", a.Config.Migrations.Path,
	)

	// Initialize authentication.
	a.Auth = auth.New(auth.NewRepository(a.DB.SQL))

	if err := a.Auth.Bootstrap(
		context.Background(),
		a.Config.Auth.BootstrapOwner.Username,
		a.Config.Auth.BootstrapOwner.Password,
	); err != nil {
		_ = a.DB.Close()
		return fmt.Errorf("bootstrap owner user: %w", err)
	}

	// Initialize events.
	eventRepository := events.NewRepository(a.DB.SQL)
	eventService := events.NewService(eventRepository)
	eventHandler := events.NewHandler(eventService)

	// Initialize event finance.
	financeRepository := finance.NewRepository(a.DB.SQL)
	financeService := finance.NewService(financeRepository)
	financeHandler := finance.NewHandler(financeService)

	// Initialize dashboard.
	dashboardRepository := dashboard.NewRepository(a.DB.SQL)
	dashboardService := dashboard.NewService(dashboardRepository)
	dashboardHandler := dashboard.NewHandler(dashboardService)

	// Initialize finance reports.
	financeReportRepository := financeReport.NewRepository(a.DB.SQL)
	financeReportService := financeReport.NewService(financeReportRepository)
	financeReportHandler := financeReport.NewHandler(financeReportService)

	// Initialize worker and wage management.
	workerRepository := workers.NewRepository(a.DB.SQL)
	workerService := workers.NewService(workerRepository)
	workerHandler := workers.NewHandler(
		workerService,
		auth.CurrentUserIdentity,
	)

	a.Logger.Info("worker management initialized")

	// Build the application router with all modules.
	handler := buildHTTPHandler(
		a.DB.SQL,
		a.Auth,
		eventHandler,
		financeHandler,
		dashboardHandler,
		financeReportHandler,
		workerHandler,
		a.Logger,
		a.Config.HTTP.FrontendOrigin,
	)

	a.HTTPServer = httpserver.New(
		a.Config.HTTP.Host,
		a.Config.HTTP.Port,
		handler,
	)

	go func() {
		if err := a.HTTPServer.Start(); err != nil {
			a.Logger.ErrorWithCause(
				"http server stopped unexpectedly",
				err,
			)
		}
	}()

	signal := waitForShutdownSignal()

	a.Logger.Info(
		"shutdown signal received",
		"signal", signal.String(),
	)

	return a.shutdown()
}
