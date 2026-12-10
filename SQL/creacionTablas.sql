--Creación de la base de datos:--

CREATE TABLE Usuario (
    uuid TEXT PRIMARY KEY,
    foto BLOB,
    Usuario TEXT UNIQUE NOT NULL,
    Contrasena TEXT NOT NULL
);


CREATE TABLE Alumno (
    idAlum TEXT PRIMARY KEY,
    foto BLOB,
    alias TEXT,
    Usuario TEXT UNIQUE NOT NULL,
    FOREIGN KEY (idAlum) REFERENCES Usuario(uuid)
);


CREATE TABLE Opciones_Personalizacion (
    idOpc INTEGER PRIMARY KEY AUTOINCREMENT,
    Confeti BOOLEAN,
    tamano_letra BOOLEAN,
    tema TEXT,
    recordatorio BOOLEAN
);


CREATE TABLE Opciones_Accesibilidad (
     idAcc INTEGER PRIMARY KEY AUTOINCREMENT,
     independencia BOOLEAN,
     menos_estimulos BOOLEAN,
     alumno_pictogramas BOOLEAN,
     alumno_texto BOOLEAN, --si ambas estan activadas se muestran las 2 al crear tareas
     contraste_alto BOOLEAN,
     transiciones_lentas BOOLEAN

);


CREATE TABLE Alumno_Tiene_Opciones_Accesibilidad (
    idAlum TEXT,
    idAcc INTEGER,
    PRIMARY KEY (idAlum, idAcc),
    FOREIGN KEY (idAlum) REFERENCES Alumno(idAlum) ON DELETE CASCADE,
    FOREIGN KEY (idAcc) REFERENCES Opciones_Accesibilidad(idAcc) ON DELETE CASCADE
);


 CREATE TABLE Alumno_Tiene_Opciones_Personalizacion (
     idAlum TEXT,
     idOpc INTEGER,
     PRIMARY KEY (idAlum, idOpc),
     FOREIGN KEY (idAlum) REFERENCES Alumno(idAlum) ON DELETE CASCADE,
     FOREIGN KEY (idOpc) REFERENCES Opciones_Personalizacion(idOpc) ON DELETE CASCADE
 );


CREATE TABLE Tutor (
    idTutor TEXT PRIMARY KEY,
    foto BLOB,
    Usuario TEXT UNIQUE NOT NULL,
    FOREIGN KEY (idTutor) REFERENCES Usuario(uuid)
);


CREATE TABLE Profesor (
    idTutor TEXT PRIMARY KEY,
    FOREIGN KEY (idTutor) REFERENCES Tutor(idTutor)
);

CREATE TABLE Familiar (
    idTutor TEXT PRIMARY KEY,
    FOREIGN KEY (idTutor) REFERENCES Tutor(idTutor)
);

CREATE TABLE Administrador (
    idTutor TEXT PRIMARY KEY,
    FOREIGN KEY (idTutor) REFERENCES Tutor(idTutor)
);


CREATE TABLE Tutoria (
    idTutor TEXT,
    idAlum TEXT,
    PRIMARY KEY (idTutor, idAlum),
    FOREIGN KEY (idTutor) REFERENCES Tutor(idTutor) ON DELETE CASCADE,
    FOREIGN KEY (idAlum) REFERENCES Alumno(idAlum) ON DELETE CASCADE
);


CREATE TABLE Clase (
    idClase INTEGER PRIMARY KEY AUTOINCREMENT,
    nombre TEXT UNIQUE NOT NULL
);


CREATE TABLE Clase_Tiene_Profesor (
    idClase INTEGER,
    idProfesor TEXT,
    PRIMARY KEY (idClase, idProfesor),
    FOREIGN KEY (idClase) REFERENCES Clase(idClase) ON DELETE CASCADE,
    FOREIGN KEY (idProfesor) REFERENCES Profesor(idTutor) ON DELETE CASCADE
);


CREATE TABLE Clase_Tiene_Alumno (
    idClase INTEGER,
    idAlum TEXT,
    PRIMARY KEY (idClase, idAlum),
    FOREIGN KEY (idClase) REFERENCES Clase(idClase) ON DELETE CASCADE,
    FOREIGN KEY (idAlum) REFERENCES Alumno(idAlum) ON DELETE CASCADE
);


CREATE TABLE Clase_Tiene_Actividad (
    idClase INTEGER,
    idActividad INTEGER,
    PRIMARY KEY (idClase, idActividad),
    FOREIGN KEY (idClase) REFERENCES Clase(idClase) ON DELETE CASCADE,
    FOREIGN KEY (idActividad) REFERENCES Actividad(idActividad) ON DELETE CASCADE
);


CREATE TABLE Actividad (
    idActividad INTEGER PRIMARY KEY AUTOINCREMENT,
    idTipo TEXT,
    FechaInicio TEXT NOT NULL,
    FechaFin TEXT NOT NULL,
    Descripcion TEXT,
    idPlan INTEGER,
    FOREIGN KEY (idTipo) REFERENCES Tipo_Actividad(idTipo),
    FOREIGN KEY (idPlan) REFERENCES PlanB(idPlan)
);


CREATE TABLE Tipo_Actividad (
    idTipo TEXT PRIMARY KEY
);

INSERT INTO Tipo_Actividad (idTipo)
VALUES 
    ('personal'),
    ('reprografia'),
    ('comedor'),
    ('menu'),
    ('visita');


CREATE TABLE Alumno_Completa_Actividad (
    idAlum TEXT,
    idActividad INTEGER,
    evaluacion TEXT,
    completa BOOLEAN NOT NULL,
    PRIMARY KEY (idAlum, idActividad),
    FOREIGN KEY (idAlum) REFERENCES Alumno(idAlum) ON DELETE CASCADE,
    FOREIGN KEY (idActividad) REFERENCES Actividad(idActividad) ON DELETE CASCADE
);


CREATE TABLE Actividad_Tiene_Picto (
    idPict INTEGER,
    idActividad INTEGER,
    Orden INTEGER NOT NULL,
    PRIMARY KEY (idPict, idActividad, Orden),
    FOREIGN KEY (idActividad) REFERENCES Actividad(idActividad) ON DELETE CASCADE
);


CREATE TABLE PlanB (
    idPlan INTEGER PRIMARY KEY AUTOINCREMENT,
    descripcion TEXT NOT NULL,
    idTutor TEXT,
    --publico BOOLEAN NOT NULL,
    Nombre TEXT NOT NULL,
    FOREIGN KEY (idTutor) REFERENCES Tutor(idTutor)
);


CREATE TABLE Plan_Tiene_Pictograma (
    idPlan INTEGER,
    idPicto INTEGER,
    orden INTEGER NOT NULL,
    PRIMARY KEY (idPlan, idPicto, orden),
    FOREIGN KEY (idPlan) REFERENCES PlanB(idPlan) ON DELETE CASCADE
);


CREATE TABLE Tipo_Menu (
    idMenu TEXT PRIMARY KEY
);

INSERT INTO Tipo_Menu (idMenu)
VALUES 
    ('hiposodica'),
    ('triturada'),
    ('sin gluten'),
    ('basica'),
    ('no come');


CREATE TABLE Alumno_Menu(
    idAlum TEXT,
    idMenu TEXT,
    PRIMARY KEY (idAlum),
    FOREIGN KEY (idMenu) REFERENCES Tipo_Menu(idMenu) ON DELETE CASCADE,
    FOREIGN KEY (idAlum) REFERENCES Alumno(idAlum) ON DELETE CASCADE
);

CREATE TABLE Menu_entregado (
    idAlum TEXT PRIMARY KEY,
    entregado BOOLEAN,
    FOREIGN KEY (idAlum) REFERENCES Alumno(idAlum) ON DELETE CASCADE
);
