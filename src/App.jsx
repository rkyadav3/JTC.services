import { Navigate, Route, Routes, useLocation } from 'react-router-dom';
import { useEffect } from 'react';
import Landing from './pages/Landing.jsx';
import Login from './pages/Login.jsx';
import Signup from './pages/Signup.jsx';
import ForgotPassword from './pages/ForgotPassword.jsx';
import ResetPassword from './pages/ResetPassword.jsx';
import PartnerLogin from './pages/PartnerLogin.jsx';
import DivisionPage from './pages/DivisionPage.jsx';
import Finance from './pages/Finance.jsx';
import Offerings from './pages/Offerings.jsx';
import MyRequests from './pages/MyRequests.jsx';
import Profile from './pages/Profile.jsx';
import PartnerPortal from './pages/PartnerPortal.jsx';
import AdminDashboard from './pages/AdminDashboard.jsx';
import Marketplace from './pages/Marketplace.jsx';
import SellerConsole from './pages/SellerConsole.jsx';
import Dashboard from './pages/Dashboard.jsx';
import Messages from './pages/Messages.jsx';
import Support from './pages/Support.jsx';
import Meetings from './pages/Meetings.jsx';
import MeetingRoom from './pages/MeetingRoom.jsx';
import RequireRole from './components/RequireRole.jsx';

const EVERYONE = ['customer', 'provider', 'partner', 'staff', 'superadmin'];

function ScrollToTop() {
  const { pathname } = useLocation();
  useEffect(() => { window.scrollTo(0, 0); }, [pathname]);
  return null;
}

export default function App() {
  return (
    <>
      <ScrollToTop />
      <Routes>
        <Route path="/" element={<Landing />} />
        <Route path="/login" element={<Login />} />
        <Route path="/signup" element={<Signup />} />
        <Route path="/forgot-password" element={<ForgotPassword />} />
        <Route path="/reset-password" element={<ResetPassword />} />
        <Route path="/partner/login" element={<PartnerLogin />} />
        <Route path="/grow" element={<DivisionPage key="grow" pillar="grow" />} />
        <Route path="/run" element={<DivisionPage key="run" pillar="run" />} />
        <Route path="/visibility" element={<DivisionPage key="visibility" pillar="visibility" />} />
        <Route path="/finance" element={<Finance />} />
        <Route path="/grow/offerings" element={<Offerings key="grow" pillar="grow" />} />
        <Route path="/run/offerings" element={<Offerings key="run" pillar="run" />} />
        <Route path="/visibility/offerings" element={<Offerings key="visibility" pillar="visibility" />} />
        <Route path="/finance/offerings" element={<Offerings key="finance" pillar="finance" />} />
        <Route path="/marketplace" element={<Marketplace />} />
        <Route path="/vendor" element={<RequireRole roles={['customer', 'provider', 'staff', 'superadmin']}><SellerConsole key="vendor" kind="vendor" /></RequireRole>} />
        <Route path="/pines" element={<RequireRole roles={['customer', 'provider', 'staff', 'superadmin']}><SellerConsole key="pines" kind="pines" /></RequireRole>} />
        <Route path="/dashboard" element={<RequireRole roles={EVERYONE}><Dashboard /></RequireRole>} />
        <Route path="/messages" element={<RequireRole roles={EVERYONE}><Messages /></RequireRole>} />
        <Route path="/meetings" element={<RequireRole roles={EVERYONE}><Meetings /></RequireRole>} />
        <Route path="/meetings/:id" element={<RequireRole roles={EVERYONE}><MeetingRoom /></RequireRole>} />
        <Route path="/support" element={<RequireRole roles={['customer', 'provider', 'partner']}><Support /></RequireRole>} />
        <Route path="/my-requests" element={<RequireRole roles={['customer']}><MyRequests /></RequireRole>} />
        <Route path="/profile" element={<RequireRole roles={EVERYONE}><Profile /></RequireRole>} />
        <Route path="/partner" element={<RequireRole roles={['partner']}><PartnerPortal /></RequireRole>} />
        <Route path="/admin" element={<RequireRole roles={['staff', 'superadmin']}><AdminDashboard /></RequireRole>} />
        <Route path="*" element={<Navigate to="/" replace />} />
      </Routes>
    </>
  );
}
