import { Navigate } from 'react-router-dom';

// Protege una pantalla: sin sesión va al login; con otro rol, al catálogo
export default function RutaProtegida({ rol, children }) {
    const usuario = JSON.parse(localStorage.getItem('usuario') || 'null');
    if (!usuario) return <Navigate to="/login" replace />;
    if (rol && usuario.idRol !== rol) return <Navigate to="/" replace />;
    return children;
}