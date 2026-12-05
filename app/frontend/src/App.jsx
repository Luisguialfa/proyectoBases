import { Routes, Route } from 'react-router-dom';
import Login from './pages/Login';
import Inicio from './pages/Inicio';
import Catalogo from './pages/Catalogo';
import Detalle from './pages/Detalle';

export default function App() {
  return (
    <Routes>
      <Route path="/login" element={<Login />} />
      <Route path="/" element={<Catalogo />} />
      <Route path="/admin" element={<Inicio />} />
      <Route path="/producto/:id" element={<Detalle />} />
    </Routes>
  );
}