package router

import (
	"net/http"
	"strings"

	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/auth"
	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/dashboard"
	appErrors "github.com/vamshi1188/Sadgurucatering_os/backend/internal/errors"
	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/events"
	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/finance"
	financeReport "github.com/vamshi1188/Sadgurucatering_os/backend/internal/finance/report"
	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/health"
	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/response"
	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/workers"
)

type Router struct {
	apiRoutes     map[string]http.Handler
	auth          *auth.Handler
	events        *events.Handler
	finance       *finance.Handler
	financeReport *financeReport.Handler
	dashboard     *dashboard.Handler
	workers       *workers.Handler
}

func New(authHandler ...*auth.Handler) http.Handler {
	var handler *auth.Handler

	if len(authHandler) > 0 {
		handler = authHandler[0]
	}

	return NewWithFinance(handler, nil, nil)
}

func NewWithEvents(
	authHandler *auth.Handler,
	eventHandler *events.Handler,
) http.Handler {
	return NewWithFinance(authHandler, eventHandler, nil)
}

func NewWithFinance(
	authHandler *auth.Handler,
	eventHandler *events.Handler,
	financeHandler *finance.Handler,
) http.Handler {
	return NewWithDashboard(authHandler, eventHandler, financeHandler, nil)
}

func NewWithDashboard(
	authHandler *auth.Handler,
	eventHandler *events.Handler,
	financeHandler *finance.Handler,
	dashboardHandler *dashboard.Handler,
) http.Handler {
	return NewWithFinanceReport(
		authHandler,
		eventHandler,
		financeHandler,
		dashboardHandler,
		nil,
	)
}

func NewWithFinanceReport(
	authHandler *auth.Handler,
	eventHandler *events.Handler,
	financeHandler *finance.Handler,
	dashboardHandler *dashboard.Handler,
	financeReportHandler *financeReport.Handler,
) http.Handler {
	return NewWithWorkers(
		authHandler,
		eventHandler,
		financeHandler,
		dashboardHandler,
		financeReportHandler,
		nil,
	)
}

func NewWithWorkers(
	authHandler *auth.Handler,
	eventHandler *events.Handler,
	financeHandler *finance.Handler,
	dashboardHandler *dashboard.Handler,
	financeReportHandler *financeReport.Handler,
	workerHandler *workers.Handler,
) http.Handler {
	router := &Router{
		apiRoutes:     make(map[string]http.Handler),
		auth:          authHandler,
		events:        eventHandler,
		finance:       financeHandler,
		financeReport: financeReportHandler,
		dashboard:     dashboardHandler,
		workers:       workerHandler,
	}

	router.registerV1Routes()

	return router
}

func (r *Router) registerV1Routes() {
	r.registerAPI(
		http.MethodGet,
		"/api/v1/health",
		http.HandlerFunc(health.Handler),
	)

	if r.auth != nil {
		r.registerAPI(
			http.MethodGet,
			"/api/v1/users",
			r.auth.RequireOwner(http.HandlerFunc(r.auth.ListUsers)),
		)
		r.registerAPI(
			http.MethodPost,
			"/api/v1/users",
			r.auth.RequireOwner(http.HandlerFunc(r.auth.CreateUser)),
		)
		r.registerAPI(
			http.MethodPost,
			"/api/v1/auth/login",
			http.HandlerFunc(r.auth.Login),
		)

		r.registerAPI(
			http.MethodGet,
			"/api/v1/auth/session",
			http.HandlerFunc(r.auth.Session),
		)

		r.registerAPI(
			http.MethodPost,
			"/api/v1/auth/logout",
			http.HandlerFunc(r.auth.Logout),
		)

		r.registerAPI(
			http.MethodPost,
			"/api/v1/auth/change-password",
			r.auth.Require(http.HandlerFunc(r.auth.ChangePassword)),
		)
	}

	if r.auth != nil && r.finance != nil {
		r.registerAPI(
			http.MethodPost,
			"/api/v1/events/{id}/income",
			r.auth.RequireOwner(http.HandlerFunc(r.finance.AddIncome)),
		)

		r.registerAPI(
			http.MethodPost,
			"/api/v1/events/{id}/expenses",
			r.auth.RequireOwner(http.HandlerFunc(r.finance.AddExpense)),
		)

		r.registerAPI(
			http.MethodGet,
			"/api/v1/events/{id}/financials",
			r.auth.Require(http.HandlerFunc(r.finance.GetFinancials)),
		)
	}

	if r.auth != nil && r.dashboard != nil {
		for path, action := range map[string]http.HandlerFunc{
			"analytics": r.dashboard.Analytics,
			"workforce": r.dashboard.Workforce,
			"calendar":  r.dashboard.Calendar,
			"upcoming":  r.dashboard.Upcoming,
		} {
			r.registerAPI(http.MethodGet, "/api/v1/dashboard/"+path, r.auth.Require(action))
		}
		r.registerAPI(http.MethodGet, "/api/v1/dashboard/summary", r.auth.Require(http.HandlerFunc(r.dashboard.Summary)))
	}

	if r.auth != nil && r.financeReport != nil {
		r.registerAPI(
			http.MethodGet,
			"/api/v1/finance/summary",
			r.auth.Require(http.HandlerFunc(r.financeReport.Summary)),
		)
	}

	if r.auth != nil && r.events != nil {
		r.registerAPI(
			http.MethodPost,
			"/api/v1/events",
			r.auth.RequireOwner(http.HandlerFunc(r.events.Create)),
		)

		r.registerAPI(
			http.MethodGet,
			"/api/v1/events",
			r.auth.Require(http.HandlerFunc(r.events.List)),
		)
	}
}

func (r *Router) registerAPI(
	method string,
	path string,
	handler http.Handler,
) {
	r.apiRoutes[method+" "+path] = handler
}

func (r *Router) ServeHTTP(
	w http.ResponseWriter,
	req *http.Request,
) {
	if handler, ok := r.apiRoutes[req.Method+" "+req.URL.Path]; ok {
		handler.ServeHTTP(w, req)
		return
	}

	// Worker routes must be handled before the generic
	// event routes to avoid incorrect route matching.
	if workers.IsWorkerPath(req.URL.Path) {
		if r.auth == nil || r.workers == nil {
			response.WriteError(
				w,
				appErrors.NotFoundError("Resource not found"),
			)
			return
		}

		r.auth.Require(r.workers).ServeHTTP(w, req)
		return
	}

	if r.auth != nil && strings.HasPrefix(req.URL.Path, "/api/v1/users/") {
		if strings.HasSuffix(req.URL.Path, "/reset-password") &&
			req.Method == http.MethodPost {
			r.auth.RequireOwner(http.HandlerFunc(r.auth.ResetPassword)).ServeHTTP(w, req)
			return
		}
		if !strings.Contains(strings.TrimPrefix(req.URL.Path, "/api/v1/users/"), "/") {
			switch req.Method {
			case http.MethodPatch:
				r.auth.RequireOwner(http.HandlerFunc(r.auth.UpdateUser)).ServeHTTP(w, req)
				return
			case http.MethodDelete:
				r.auth.RequireOwner(http.HandlerFunc(r.auth.DeleteUser)).ServeHTTP(w, req)
				return
			}
		}
	}

	if r.finance != nil &&
		strings.HasPrefix(req.URL.Path, "/api/v1/events/") {
		if strings.Contains(req.URL.Path, "/expenses/") &&
			req.Method == http.MethodDelete &&
			r.auth != nil {
			r.auth.RequireOwner(
				http.HandlerFunc(r.finance.DeleteExpense),
			).ServeHTTP(w, req)
			return
		}

		if strings.Contains(req.URL.Path, "/income/") &&
			req.Method == http.MethodDelete &&
			r.auth != nil {
			r.auth.RequireOwner(
				http.HandlerFunc(r.finance.DeleteIncome),
			).ServeHTTP(w, req)
			return
		}

		if strings.HasSuffix(req.URL.Path, "/income") &&
			req.Method == http.MethodPost &&
			r.auth != nil {
			r.auth.RequireOwner(
				http.HandlerFunc(r.finance.AddIncome),
			).ServeHTTP(w, req)
			return
		}

		if strings.HasSuffix(req.URL.Path, "/expenses") &&
			req.Method == http.MethodPost &&
			r.auth != nil {
			r.auth.RequireOwner(
				http.HandlerFunc(r.finance.AddExpense),
			).ServeHTTP(w, req)
			return
		}

		if strings.HasSuffix(req.URL.Path, "/financials") &&
			req.Method == http.MethodGet &&
			r.auth != nil {
			r.auth.Require(
				http.HandlerFunc(r.finance.GetFinancials),
			).ServeHTTP(w, req)
			return
		}
	}

	if r.events != nil &&
		strings.HasPrefix(req.URL.Path, "/api/v1/events/") {
		if req.Method == http.MethodPatch && r.auth != nil && !strings.Contains(strings.TrimPrefix(req.URL.Path, "/api/v1/events/"), "/") {
			r.auth.RequireOwner(http.HandlerFunc(r.events.Update)).ServeHTTP(w, req)
			return
		}

		if req.Method == http.MethodDelete && r.auth != nil {
			r.auth.RequireOwner(
				http.HandlerFunc(r.events.Delete),
			).ServeHTTP(w, req)
			return
		}

		if req.Method == http.MethodGet {
			if r.auth == nil {
				response.WriteError(
					w,
					appErrors.NotFoundError("Resource not found"),
				)
				return
			}

			r.auth.Require(
				http.HandlerFunc(r.events.GetByID),
			).ServeHTTP(w, req)
			return
		}
	}

	if r.events != nil &&
		strings.HasPrefix(req.URL.Path, "/api/v1/events/") &&
		strings.HasSuffix(req.URL.Path, "/status") {
		if req.Method == http.MethodPatch && r.auth != nil {
			r.auth.RequireOwner(
				http.HandlerFunc(r.events.UpdateStatus),
			).ServeHTTP(w, req)
			return
		}
	}

	if len(req.URL.Path) >= len("/api/") &&
		req.URL.Path[:len("/api/")] == "/api/" {
		response.WriteError(
			w,
			appErrors.NotFoundError("Resource not found"),
		)
		return
	}

	http.NotFound(w, req)
}

// WithOwnerFinance isolates private statement reads and writes from the
// supervisor-readable finance and dashboard routes.
func WithOwnerFinance(next, private http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if strings.HasPrefix(r.URL.Path, "/api/v1/owners/") {
			private.ServeHTTP(w, r)
			return
		}
		next.ServeHTTP(w, r)
	})
}
