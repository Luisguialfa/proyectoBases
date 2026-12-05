import { Routes, Route } from 'react-router-dom';
import Login from './pages/Login';
import Registro from './pages/Registro';
import Inicio from './pages/Inicio';
import Catalogo from './pages/Catalogo';
import Detalle from './pages/Detalle';
import RutaProtegida from './components/RutaProtegida';
import Perfil from './pages/Perfil';

export default function App() {
  return (
    <Routes>
      <Route path="/login" element={<Login />} />
      <Route path="/registro" element={<Registro />} />
      <Route path="/" element={<Catalogo />} />
      <Route path="/producto/:id" element={<Detalle />} />
      <Route path="/admin" element={<RutaProtegida rol={1}><Inicio /></RutaProtegida>} />
      <Route path="/perfil" element={<RutaProtegida rol={2}><Perfil /></RutaProtegida>} />
    </Routes>
  );
}