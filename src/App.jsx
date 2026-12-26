import { Navigate, Route, Routes, useLocation } from 'react-router-dom';
import { lazy, Suspense, useEffect } from 'react';
import Landing from './pages/Landing.jsx';
const Home = lazy(() => import('./pages/Home.jsx'));
import Login from './pages/Login.jsx';
import Signup from './pages/Signup.jsx';
const ForgotPassword = lazy(() => import('./pages/ForgotPassword.jsx'));
const ResetPassword = lazy(() => import('./pages/ResetPassword.jsx'));
const PartnerLogin = lazy(() => import('./pages/PartnerLogin.jsx'));
const Contact = lazy(() => import('./pages/PublicPages.jsx').then((m) => ({ default: m.Contact })));
const Learners = lazy(() => import('./pages/PublicPages.jsx').then((m) => ({ default: m.Learners })));
const Startups = lazy(() => import('./pages/PublicPages.jsx').then((m) => ({ default: m.Startups })));
const DivisionPage = lazy(() => import('./pages/DivisionPage.jsx'));
const Finance = lazy(() => import('./pages/Finance.jsx'));
const Offerings = lazy(() => import('./pages/Offerings.jsx'));
const OfferingPage = lazy(() => import('./pages/OfferingPage.jsx'));
const Welcome = lazy(() => import('./pages/Welcome.jsx'));
const PriceList = lazy(() => import('./pages/PriceList.jsx'));
const OfferingsList = lazy(() => import('./pages/OfferingsList.jsx'));
const Advanced = lazy(() => import('./pages/Advanced.jsx'));
const MyRequests = lazy(() => import('./pages/MyRequests.jsx'));
const Profile = lazy(() => import('./pages/Profile.jsx'));
const PartnerPortal = lazy(() => import('./pages/PartnerPortal.jsx'));
const AdminDashboard = lazy(() => import('./pages/AdminDashboard.jsx'));
const Marketplace = lazy(() => import('./pages/Marketplace.jsx'));
const SellerConsole = lazy(() => import('./pages/SellerConsole.jsx'));
const Dashboard = lazy(() => import('./pages/Dashboard.jsx'));
const Messages = lazy(() => import('./pages/Messages.jsx'));
const Support = lazy(() => import('./pages/Support.jsx'));
const Meetings = lazy(() => import('./pages/Meetings.jsx'));
const MeetingRoom = lazy(() => import('./pages/MeetingRoom.jsx'));
import RequireRole, { Loading } from './components/RequireRole.jsx';
import SectionGate from './components/SectionGate.jsx';
const Problems = lazy(() => import('./pages/Problems.jsx'));
const DealPage = lazy(() => import('./pages/Deals.jsx').then((m) => ({ default: m.DealPage })));
const DealPaper = lazy(() => import('./pages/Deals.jsx').then((m) => ({ default: m.DealPaper })));
const DealsList = lazy(() => import('./pages/Deals.jsx').then((m) => ({ default: m.DealsList })));
const Quotes = lazy(() => import('./pages/Quotes.jsx'));
const Engineers = lazy(() => import('./pages/Engineers.jsx'));
const Resell = lazy(() => import('./pages/Resell.jsx'));
const Tools = lazy(() => import('./pages/Tools.jsx'));
const BusinessView = lazy(() => import('./pages/Business.jsx').then((m) => ({ default: m.BusinessView })));
const Directory = lazy(() => import('./pages/Business.jsx').then((m) => ({ default: m.Directory })));
const MyBusiness = lazy(() => import('./pages/Business.jsx').then((m) => ({ default: m.MyBusiness })));
import { useAuth } from './lib/auth.jsx';
import { claimReferral } from './lib/b2b.js';

const EVERYONE = ['customer', 'provider', 'partner', 'staff', 'superadmin'];
const BUSINESS = ['customer', 'provider'];
const need = (roles, el) => <RequireRole roles={roles}>{el}</RequireRole>;

// A sign-up link carries ?ref=CODE (the business that invited them). Signup keeps it; once they are in, it is linked once (Rules R11.3).
function ReferralClaim() {
  const { user } = useAuth();
  useEffect(() => {
    const code = (() => { try { return localStorage.getItem('jt-ref'); } catch { return null; } })();
    if (!user || !code || !BUSINESS.includes(user.role)) return;
    try { localStorage.removeItem('jt-ref'); } catch { /* private mode */ }
    claimReferral(code).catch(() => {});
  }, [user]);
  return null;
}

function ScrollToTop() {
  const { pathname } = useLocation();
  useEffect(() => { window.scrollTo(0, 0); }, [pathname]);
  return null;
}

export default function App() {
  return (
    <>
      <ScrollToTop />
      <ReferralClaim />
      <Suspense fallback={<Loading />}>
      <Routes>
        <Route path="/" element={<Landing />} />
        <Route path="/login" element={<Login />} />
        <Route path="/signup" element={<Signup />} />
        <Route path="/register" element={<Signup />} />
        <Route path="/contact" element={<Contact />} />
        <Route path="/learners" element={<Learners />} />
        <Route path="/startups" element={<Startups />} />
        <Route path="/forgot-password" element={<ForgotPassword />} />
        <Route path="/reset-password" element={<ResetPassword />} />
        <Route path="/partner/login" element={<PartnerLogin />} />
        {/* The four sections and the marketplace are for signed-in businesses only (Rules R11.1) */}
        <Route path="/home" element={need(EVERYONE, <Home />)} />
        <Route path="/grow" element={need(EVERYONE, <SectionGate pillar="grow"><DivisionPage key="grow" pillar="grow" /></SectionGate>)} />
        <Route path="/run" element={need(EVERYONE, <SectionGate pillar="run"><DivisionPage key="run" pillar="run" /></SectionGate>)} />
        <Route path="/visibility" element={need(EVERYONE, <SectionGate pillar="visibility"><DivisionPage key="visibility" pillar="visibility" /></SectionGate>)} />
        <Route path="/finance" element={need(EVERYONE, <SectionGate pillar="finance"><Finance /></SectionGate>)} />
        <Route path="/grow/offerings" element={need(EVERYONE, <SectionGate pillar="grow"><Offerings key="grow" pillar="grow" /></SectionGate>)} />
        <Route path="/run/offerings" element={need(EVERYONE, <SectionGate pillar="run"><Offerings key="run" pillar="run" /></SectionGate>)} />
        <Route path="/visibility/offerings" element={need(EVERYONE, <SectionGate pillar="visibility"><Offerings key="visibility" pillar="visibility" /></SectionGate>)} />
        <Route path="/finance/offerings" element={need(EVERYONE, <SectionGate pillar="finance"><Offerings key="finance" pillar="finance" /></SectionGate>)} />
        <Route path="/grow/offerings/:key" element={need(EVERYONE, <SectionGate pillar="grow"><OfferingPage key="grow" pillar="grow" /></SectionGate>)} />
        <Route path="/run/offerings/:key" element={need(EVERYONE, <SectionGate pillar="run"><OfferingPage key="run" pillar="run" /></SectionGate>)} />
        <Route path="/visibility/offerings/:key" element={need(EVERYONE, <SectionGate pillar="visibility"><OfferingPage key="visibility" pillar="visibility" /></SectionGate>)} />
        <Route path="/finance/offerings/:key" element={need(EVERYONE, <SectionGate pillar="finance"><OfferingPage key="finance" pillar="finance" /></SectionGate>)} />
        <Route path="/welcome" element={need(BUSINESS, <Welcome />)} />
        <Route path="/marketplace" element={need(EVERYONE, <Marketplace />)} />
        <Route path="/problems" element={need(BUSINESS, <Problems />)} />
        <Route path="/deals" element={need(BUSINESS, <DealsList />)} />
        <Route path="/deals/:id" element={need(BUSINESS, <DealPage />)} />
        <Route path="/deals/:id/paper" element={need([...BUSINESS, 'staff', 'superadmin'], <DealPaper />)} />
        <Route path="/quotes" element={need(BUSINESS, <Quotes />)} />
        <Route path="/engineers" element={need(BUSINESS, <Engineers />)} />
        <Route path="/resell" element={need(['provider'], <Resell />)} />
        <Route path="/tools" element={need(BUSINESS, <Tools />)} />
        <Route path="/pricing" element={need([...BUSINESS, 'staff', 'superadmin'], <PriceList />)} />
        <Route path="/advanced" element={need(BUSINESS, <Advanced />)} />
        <Route path="/offerings-list" element={need([...BUSINESS, 'staff', 'superadmin'], <OfferingsList />)} />
        <Route path="/business" element={need(BUSINESS, <MyBusiness />)} />
        <Route path="/business/:slug" element={need(EVERYONE, <BusinessView />)} />
        <Route path="/businesses" element={need(EVERYONE, <Directory />)} />
        <Route path="/vendor" element={<RequireRole roles={['customer', 'provider', 'staff', 'superadmin']}><SellerConsole key="vendor" kind="vendor" /></RequireRole>} />
        <Route path="/pines" element={<RequireRole roles={['customer', 'provider', 'staff', 'superadmin']}><SellerConsole key="pines" kind="pines" /></RequireRole>} />
        <Route path="/dashboard" element={<RequireRole roles={EVERYONE}><Dashboard /></RequireRole>} />
        <Route path="/messages" element={<RequireRole roles={EVERYONE}><Messages /></RequireRole>} />
        <Route path="/meetings" element={<RequireRole roles={EVERYONE}><Meetings /></RequireRole>} />
        <Route path="/meetings/:id" element={<RequireRole roles={EVERYONE}><MeetingRoom /></RequireRole>} />
        <Route path="/support" element={<RequireRole roles={['customer', 'provider', 'partner']}><Support /></RequireRole>} />
        <Route path="/my-requests" element={<RequireRole roles={BUSINESS}><MyRequests /></RequireRole>} />
        <Route path="/profile" element={<RequireRole roles={EVERYONE}><Profile /></RequireRole>} />
        <Route path="/partner" element={<RequireRole roles={['partner']}><PartnerPortal /></RequireRole>} />
        <Route path="/admin" element={<RequireRole roles={['staff', 'superadmin']}><AdminDashboard /></RequireRole>} />
        <Route path="*" element={<Navigate to="/" replace />} />
      </Routes>
      </Suspense>
    </>
  );
}
